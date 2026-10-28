#include "ble_sensors.h"
#include <zephyr/kernel.h>
#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/conn.h>
#include <zephyr/bluetooth/gatt.h>
#include <zephyr/sys/printk.h>
#include <stdio.h>
#include <string.h>
#include <inttypes.h>
#include <stdarg.h>

/* All values are UTF-8 text, at most 20 bytes: works with the default ATT MTU. */
#define VALUE_SIZE 21
#define VALUE_COUNT 12
#define SENSOR_UUID(id) BT_UUID_DECLARE_128(BT_UUID_128_ENCODE(0x47300000 + (id), \
                            0x1027, 0x4000, 0x8000, 0x536974655365))
static char values[VALUE_COUNT][VALUE_SIZE] = {
    "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT", "WAIT",
    "WAIT", "WAIT", "WAIT", "WAIT"
};
K_MUTEX_DEFINE(values_lock);
static bool ready;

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
    MEASUREMENT(12, 11, "Wind speed (m/s)")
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
    int err = bt_le_adv_start(BT_LE_ADV_CONN_FAST_1, advertising, ARRAY_SIZE(advertising),
                             scan_response, ARRAY_SIZE(scan_response));
    if (err) printk("BLE advertising failed: %d\n", err);
    else printk("BLE: advertising as " CONFIG_BT_DEVICE_NAME "\n");
}
K_WORK_DEFINE(advertise_work, advertise_work_handler);

static void connected(struct bt_conn *conn, uint8_t err)
{
    ARG_UNUSED(conn);
    printk("BLE connection status: %u\n", err);
    if (err) k_work_submit(&advertise_work);
}

static void disconnected(struct bt_conn *conn, uint8_t reason)
{
    ARG_UNUSED(conn);
    printk("BLE disconnected: %u\n", reason);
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
