#include "ble_sensors.h"
#include "storage.h"
#include <zephyr/kernel.h>
#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/conn.h>
#include <zephyr/bluetooth/gatt.h>
#include <zephyr/sys/printk.h>
#include <stdio.h>
#include <string.h>
#include <inttypes.h>
#include <errno.h>
#include <stdarg.h>

/* All values are UTF-8 text, at most 20 bytes: works with the default ATT MTU. */
#define VALUE_SIZE 21
#define VALUE_COUNT 16
#define MAX_BLE_CONNECTIONS CONFIG_BT_MAX_CONN
#define SENSOR_UUID(id) BT_UUID_DECLARE_128(BT_UUID_128_ENCODE(0x47300000 + (id), \
                            0x1027, 0x4000, 0x8000, 0x536974655365))
static char values[VALUE_COUNT][VALUE_SIZE] = {
    "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT",
    "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT"
};
K_MUTEX_DEFINE(values_lock);
static bool ready;
static struct bt_conn *connections[MAX_BLE_CONNECTIONS];
static uint8_t active_connections = 0;
static struct k_spinlock connection_lock;

uint8_t ble_sensors_connection_count(void)
{
    k_spinlock_key_t key = k_spin_lock(&connection_lock);
    uint8_t count = active_connections;
    k_spin_unlock(&connection_lock, key);
    return count;
}

static void format_decimal(char *destination, const char *format, ...)
{
    char formatted[64];
    va_list args;
    va_start(args, format);
    int n = vsnprintf(formatted, sizeof(formatted), format, args);
    va_end(args);
    if (n < 0 || n >= VALUE_SIZE) strcpy(destination, "OUT_OF_RANGE");
    else memcpy(destination, formatted, (size_t)n + 1);
}

static ssize_t read_value(struct bt_conn *conn, const struct bt_gatt_attr *attr,
                          void *buf, uint16_t len, uint16_t offset)
{
    char snapshot[VALUE_SIZE];
    k_mutex_lock(&values_lock, K_FOREVER);
    memcpy(snapshot, attr->user_data, sizeof(snapshot));
    k_mutex_unlock(&values_lock);
    return bt_gatt_attr_read(conn, attr, buf, len, offset, snapshot, strlen(snapshot));
}

/* Clock and history use explicit, repeatable requests; reads never advance a cursor.
 * T<UTC milliseconds> synchronizes this boot. R<byte offset> snapshots up to 160
 * bytes from the selected hourly file (legacy POWER.CSV until H<hour>). A single 0x01 means pending: repeat the read.
 * Empty data means EOF; ATT errors mean storage failure.
 */
static int64_t clock_offset;
static bool clock_set;
K_MUTEX_DEFINE(clock_lock);

#define HISTORY_CHUNK_SIZE 160

struct history_client {
    struct bt_conn *conn;

    uint8_t chunk[HISTORY_CHUNK_SIZE];

    uint16_t length;
    size_t offset;
    uint32_t hour;

    bool valid;
    bool busy;
    bool pending;

    uint32_t generation;
};

static struct history_client history_clients[MAX_BLE_CONNECTIONS];

static struct k_spinlock history_lock;

K_SEM_DEFINE(history_request, 0, 1);

/* FAT calls execute on a dedicated stack, never on the Bluetooth RX stack. */
static void history_thread(void *a, void *b, void *c)
{
    ARG_UNUSED(a);
    ARG_UNUSED(b);
    ARG_UNUSED(c);

    uint8_t chunk[HISTORY_CHUNK_SIZE];

    while (1) {

        k_sem_take(&history_request, K_FOREVER);

        while (1) {

            int selected = -1;
            size_t offset = 0;
            uint32_t generation = 0;
            uint32_t hour = 0;

            k_spinlock_key_t key = k_spin_lock(&history_lock);

            for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {

                if (history_clients[i].pending) {

                    selected = i;

                    history_clients[i].pending = false;

                    offset = history_clients[i].offset;
                    hour = history_clients[i].hour;
                    generation = history_clients[i].generation;

                    break;
                }
            }

            k_spin_unlock(&history_lock, key);

            if (selected < 0) {
                break;
            }

            char filename[16] = "POWER.CSV";
            if (hour) snprintf(filename, sizeof(filename), "H%07u.CSV", hour);
            int count = Storage_Read(
                filename,
                offset,
                chunk,
                sizeof(chunk)
            );

            if (hour && count == -ENOENT) count = 0; /* Hour with no records. */

            key = k_spin_lock(&history_lock);

            struct history_client *client =
                &history_clients[selected];

            if (client->generation == generation &&
                client->conn != NULL) {

                client->valid = count >= 0;

                if (count >= 0) {
                    memcpy(client->chunk, chunk, count);
                    client->length = count;
                } else {
                    client->length = 0;
                }

                client->busy = false;
            }

            k_spin_unlock(&history_lock, key);
        }
    }
}

K_THREAD_DEFINE(
    sd_history_thread,
    4096,
    history_thread,
    NULL,
    NULL,
    NULL,
    7,
    0,
    0
);

int64_t ble_sensors_unix_ms(void)
{
    k_mutex_lock(&clock_lock, K_FOREVER);
    int64_t result = clock_set ? k_uptime_get() + clock_offset : 0;
    k_mutex_unlock(&clock_lock);
    return result;
}

static ssize_t read_history(struct bt_conn *conn,
                            const struct bt_gatt_attr *attr,
                            void *buf,
                            uint16_t len,
                            uint16_t offset)
{
    uint8_t snapshot[HISTORY_CHUNK_SIZE];

    uint16_t size = 0;
    bool busy = false;
    bool valid = false;

    k_spinlock_key_t key = k_spin_lock(&history_lock);

    for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {

        struct history_client *client = &history_clients[i];

        if (client->conn == conn) {

            busy = client->busy;
            valid = client->valid;
            size = client->length;

            if (valid && !busy) {
                memcpy(snapshot, client->chunk, size);
            }

            break;
        }
    }

    k_spin_unlock(&history_lock, key);

    if (busy) {
        const uint8_t pending = 1;

        return bt_gatt_attr_read(
            conn, attr, buf, len, offset,
            &pending, 1
        );
    }

    if (!valid) {
        return BT_GATT_ERR(BT_ATT_ERR_UNLIKELY);
    }

    return bt_gatt_attr_read(
        conn, attr, buf, len, offset,
        snapshot, size
    );
}

static ssize_t write_history(struct bt_conn *conn,
                             const struct bt_gatt_attr *attr,
                             const void *buf,
                             uint16_t len,
                             uint16_t offset,
                             uint8_t flags)
{
    ARG_UNUSED(attr);

    if (flags & BT_GATT_WRITE_FLAG_PREPARE) {
        return BT_GATT_ERR(BT_ATT_ERR_NOT_SUPPORTED);
    }

    if (offset || len < 2 || len > 20) {
        return BT_GATT_ERR(BT_ATT_ERR_INVALID_ATTRIBUTE_LEN);
    }

    const uint8_t *command = buf;

    uint64_t value = 0;

    for (uint16_t i = 1; i < len; i++) {

        if (command[i] < '0' || command[i] > '9') {
            return BT_GATT_ERR(BT_ATT_ERR_VALUE_NOT_ALLOWED);
        }

        uint8_t digit = command[i] - '0';

        if (value > (UINT64_MAX - digit) / 10) {
            return BT_GATT_ERR(BT_ATT_ERR_VALUE_NOT_ALLOWED);
        }

        value = value * 10 + digit;
    }

    /* Time synchronization */

    if (command[0] == 'T' &&
        value >= 1577836800000ULL &&
        value <= 4102444800000ULL) {

        k_mutex_lock(&clock_lock, K_FOREVER);

        clock_offset = (int64_t)value - k_uptime_get();
        clock_set = true;

        k_mutex_unlock(&clock_lock);

        printk("Clock synchronized from phone (UTC). Valid until reset.\n");
        return len;
    }

    /* Select a UTC epoch hour. R requests then address only that file.
     * H0 restores the legacy POWER.CSV view for service tools. */
    if (command[0] == 'H' && (value == 0 ||
        (value >= 438288 && value <= 1139568))) {
        k_spinlock_key_t key = k_spin_lock(&history_lock);
        for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {
            struct history_client *client = &history_clients[i];
            if (client->conn != conn) continue;
            if (client->busy) {
                k_spin_unlock(&history_lock, key);
                return BT_GATT_ERR(BT_ATT_ERR_PROCEDURE_IN_PROGRESS);
            }
            client->hour = (uint32_t)value;
            client->valid = false;
            k_spin_unlock(&history_lock, key);
            return len;
        }
        k_spin_unlock(&history_lock, key);
        return BT_GATT_ERR(BT_ATT_ERR_UNLIKELY);
    }

    /* History request */

    if (command[0] == 'R' && value <= INT32_MAX) {

        bool found = false;

        k_spinlock_key_t key = k_spin_lock(&history_lock);

        for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {

            struct history_client *client =
                &history_clients[i];

            if (client->conn == conn) {

                found = true;

                if (client->busy) {
                    k_spin_unlock(&history_lock, key);

                    return BT_GATT_ERR(
                        BT_ATT_ERR_PROCEDURE_IN_PROGRESS
                    );
                }

                client->offset = (size_t)value;
                client->valid = false;
                client->busy = true;
                client->pending = true;

                break;
            }
        }

        k_spin_unlock(&history_lock, key);

        if (!found) {
            return BT_GATT_ERR(BT_ATT_ERR_UNLIKELY);
        }

        k_sem_give(&history_request);

        return len;
    }

    return BT_GATT_ERR(BT_ATT_ERR_VALUE_NOT_ALLOWED);
}

/* Four attributes per measurement: declaration, value, subscription, description. */
#define MEASUREMENT(id, index, description) \
    BT_GATT_CHARACTERISTIC(SENSOR_UUID(id), BT_GATT_CHRC_READ | BT_GATT_CHRC_NOTIFY, \
                           BT_GATT_PERM_READ, read_value, NULL, values[index]), \
    BT_GATT_CCC(NULL, BT_GATT_PERM_READ | BT_GATT_PERM_WRITE), \
    BT_GATT_CUD(description, BT_GATT_PERM_READ)

BT_GATT_SERVICE_DEFINE(sensor_service,
    BT_GATT_PRIMARY_SERVICE(SENSOR_UUID(0)),
    MEASUREMENT(1, 0, "Sample uptime (ms)"),
    MEASUREMENT(2, 1, "Temperature (C)"),
    MEASUREMENT(3, 2, "Solar irradiance (W/m2)"),
    MEASUREMENT(4, 3, "Wind pulses"),
    MEASUREMENT(5, 4, "Wind sample window (ms)"),
    MEASUREMENT(6, 5, "Wind frequency (Hz)"),
    MEASUREMENT(7, 6, "Solar status (0=OK)"),
    MEASUREMENT(8, 7, "Temperature status (0=OK)"),
    MEASUREMENT(9, 8, "Wind status (0=OK)"),
    MEASUREMENT(10, 9, "SD last write"),
    MEASUREMENT(11, 10, "Sample sequence"),
    MEASUREMENT(12, 11, "Wind speed (m/s)"),
    MEASUREMENT(14, 12, "Solar panel voltage (V)"),
    MEASUREMENT(15, 13, "Battery voltage (V)"),
    MEASUREMENT(16, 14, "Solar voltage status (0=OK)"),
    MEASUREMENT(17, 15, "Battery voltage status (0=OK)"),
    BT_GATT_CHARACTERISTIC(SENSOR_UUID(13), BT_GATT_CHRC_READ | BT_GATT_CHRC_WRITE,
                           BT_GATT_PERM_READ | BT_GATT_PERM_WRITE,
                           read_history, write_history, NULL)
);

static const struct bt_data advertising[] = {
    BT_DATA_BYTES(BT_DATA_FLAGS, BT_LE_AD_GENERAL | BT_LE_AD_NO_BREDR),
    BT_DATA_BYTES(BT_DATA_UUID128_ALL,
        BT_UUID_128_ENCODE(0x47300000, 0x1027, 0x4000, 0x8000, 0x536974655365)),
};
static const struct bt_data scan_response[] = {
    BT_DATA(BT_DATA_NAME_COMPLETE, CONFIG_BT_DEVICE_NAME, sizeof(CONFIG_BT_DEVICE_NAME) - 1),
};

static void advertise_work_handler(struct k_work *work)
{
    ARG_UNUSED(work);
    /* A queued restart may run after another connection has filled the slots. */
    if (ble_sensors_connection_count() >= MAX_BLE_CONNECTIONS) return;
    int err = bt_le_adv_start(BT_LE_ADV_CONN_FAST_1, advertising, ARRAY_SIZE(advertising),
                             scan_response, ARRAY_SIZE(scan_response));
    if (err && err != -EALREADY) printk("BLE advertising failed: %d\n", err);
    else if (!err) printk("BLE: advertising as " CONFIG_BT_DEVICE_NAME "\n");
}
K_WORK_DEFINE(advertise_work, advertise_work_handler);

static void connected(struct bt_conn *conn, uint8_t err)
{
    if (err) {
        printk("BLE connection failed: %u\n", err);
        return;
    }

    int slot = -1;

    /* Register connection */
    k_spinlock_key_t key = k_spin_lock(&connection_lock);

    for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {
        if (connections[i] == NULL) {
            connections[i] = conn;
            active_connections++;
            slot = i;
            break;
        }
    }

    uint8_t count = active_connections;

    k_spin_unlock(&connection_lock, key);

    if (slot < 0) {
        printk("BLE connection table full\n");
        return;
    }

    /* Initialize this connection's history state */
    key = k_spin_lock(&history_lock);

    struct history_client *client = &history_clients[slot];

    client->conn = conn;
    client->hour = 0;
    client->length = 0;
    client->offset = 0;
    client->valid = false;
    client->busy = false;
    client->pending = false;
    client->generation++;

    k_spin_unlock(&history_lock, key);

    printk("BLE connected. Active connections: %u\n", count);

    if (count < MAX_BLE_CONNECTIONS) {
        k_work_submit(&advertise_work);
    }
}

static void disconnected(struct bt_conn *conn, uint8_t reason)
{
    int slot = -1;

    /* Remove connection */
    k_spinlock_key_t key = k_spin_lock(&connection_lock);

    for (int i = 0; i < MAX_BLE_CONNECTIONS; i++) {
        if (connections[i] == conn) {
            connections[i] = NULL;

            if (active_connections > 0) {
                active_connections--;
            }

            slot = i;
            break;
        }
    }

    uint8_t count = active_connections;

    k_spin_unlock(&connection_lock, key);

    /* Clear corresponding history state */
    if (slot >= 0) {
        key = k_spin_lock(&history_lock);

        struct history_client *client = &history_clients[slot];

        client->conn = NULL;
        client->length = 0;
        client->offset = 0;
        client->valid = false;
        client->busy = false;
        client->pending = false;
        client->generation++;

        k_spin_unlock(&history_lock, key);
    }

    printk("BLE disconnected: %u\n", reason);
    printk("Active connections: %u\n", count);
}

/* Restart only after the connection object has been released. */
static void recycled(void)
{
    k_work_submit(&advertise_work);
}
BT_CONN_CB_DEFINE(sensor_callbacks) = {
    .connected = connected,
    .disconnected = disconnected,
    .recycled = recycled,
};

int ble_sensors_init(void)
{
    int err = bt_enable(NULL);
    if (err) return err;
    ready = true;
    k_work_submit(&advertise_work);
    return 0;
}

void ble_sensors_update(const SensorData *sample, bool sd_saved)
{
    static uint32_t sequence;
    if (!ready || !sample) return;
    char next[VALUE_COUNT][VALUE_SIZE] = {0};
    snprintf(next[0], VALUE_SIZE, "%" PRId64, sample->uptime_ms);
    if (!sample->temperature_status) {
        int64_t t = sample->temperature_micro_c;
        uint64_t magnitude = t < 0 ? (uint64_t)(-(t + 1)) + 1 : (uint64_t)t;
        format_decimal(next[1], "%s%" PRIu64 ".%06" PRIu64,
                 t < 0 ? "-" : "", magnitude / 1000000, magnitude % 1000000);
    } else strcpy(next[1], "INVALID");
    if (!sample->solar_status)
        snprintf(next[2], VALUE_SIZE, "%u", (unsigned)sample->solar_irradiance);
    else strcpy(next[2], "INVALID");
    if (!sample->wind_status) {
        snprintf(next[3], VALUE_SIZE, "%" PRIu32, sample->wind_pulses);
        snprintf(next[4], VALUE_SIZE, "%" PRId64, sample->wind_window_ms);
        format_decimal(next[5], "%" PRIu64 ".%03" PRIu64,
                 sample->wind_frequency_millihz / 1000,
                 sample->wind_frequency_millihz % 1000);
        format_decimal(next[11], "%" PRIu64 ".%03" PRIu64,
                       sample->wind_speed_mm_s / 1000, sample->wind_speed_mm_s % 1000);
    } else {
        strcpy(next[11], "INVALID");
        strcpy(next[3], "INVALID");
        strcpy(next[4], "INVALID");
        strcpy(next[5], "INVALID");
    }
    snprintf(next[6], VALUE_SIZE, "%d", sample->solar_status);
    snprintf(next[7], VALUE_SIZE, "%d", sample->temperature_status);
    snprintf(next[8], VALUE_SIZE, "%d", sample->wind_status);
    strcpy(next[9], sd_saved ? "SAVED" : "FAILED");
    snprintf(next[10], VALUE_SIZE, "%" PRIu32, ++sequence);
    int32_t mv[] = {sample->solar_mv, sample->battery_mv};
    int status[] = {sample->solar_voltage_status, sample->battery_voltage_status};
    for (size_t i = 0; i < 2; ++i) {
        if (status[i]) strcpy(next[12 + i], "INVALID");
        else format_decimal(next[12 + i], "%ld.%03ld", (long)(mv[i] / 1000), (long)(mv[i] % 1000));
        snprintf(next[14 + i], VALUE_SIZE, "%d", status[i]);
    }
    k_mutex_lock(&values_lock, K_FOREVER);
    memcpy(values, next, sizeof(values));
    k_mutex_unlock(&values_lock);
    for (size_t i = 0; i < VALUE_COUNT; ++i) {
        const struct bt_gatt_attr *attr = &sensor_service.attrs[2 + 4 * i];
        int err = bt_gatt_notify(NULL, attr, next[i], strlen(next[i]));
        /* No subscribers is normal; reads still return the latest sample. */
        if (err && err != -ENOTCONN && err != -EINVAL) {
            printk("BLE notification %u failed: %d\n", (unsigned)i + 1, err);
        }
    }
}
