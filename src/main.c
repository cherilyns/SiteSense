#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/irq.h>
#include <zephyr/drivers/sensor.h>
#include <zephyr/sys/printk.h>
#include <errno.h>

#include "solar.h"
#include "power_monitor.h"
#include "sd_logger.h"
#include "ble_sensors.h"

#define SAMPLE_INTERVAL_MS          60000
#define BLE_SAMPLE_INTERVAL_MS      10000
#define LOG_INTERVAL_MS             60000

#define CONNECTION_POLL_INTERVAL_MS 1000

static const struct device *const temperature_sensor =
    DEVICE_DT_GET(DT_ALIAS(temperature_sensor));

/* Passive reed switch: P0.04 to GND; reject closures within 5 ms. */
static const struct gpio_dt_spec wind_gpio =
    GPIO_DT_SPEC_GET(DT_ALIAS(anemometer), gpios);

static struct gpio_callback wind_callback;

static volatile uint32_t wind_pulses;
static uint32_t last_pulse_ms;
static bool have_pulse;
static int64_t wind_window_start;


/* ============================================================
 * Wind sensor
 * ============================================================ */

static void wind_edge(
    const struct device *port,
    struct gpio_callback *cb,
    uint32_t pins)
{
    ARG_UNUSED(port);
    ARG_UNUSED(cb);
    ARG_UNUSED(pins);

    uint32_t now = k_uptime_get_32();

    if (!have_pulse || (uint32_t)(now - last_pulse_ms) >= 5U) {
        last_pulse_ms = now;
        have_pulse = true;
        wind_pulses++;
    }
}


static int wind_init(void)
{
    if (!gpio_is_ready_dt(&wind_gpio)) {
        return -ENODEV;
    }

    int err = gpio_pin_configure_dt(&wind_gpio, GPIO_INPUT);

    if (err) {
        return err;
    }

    gpio_init_callback(
        &wind_callback,
        wind_edge,
        BIT(wind_gpio.pin)
    );

    err = gpio_add_callback(wind_gpio.port, &wind_callback);

    if (err) {
        return err;
    }

    wind_window_start = k_uptime_get();

    return gpio_pin_interrupt_configure_dt(
        &wind_gpio,
        GPIO_INT_EDGE_TO_ACTIVE
    );
}


static void wind_sample(SensorData *sample)
{
    unsigned int key = irq_lock();

    int64_t now = k_uptime_get();

    sample->wind_pulses = wind_pulses;

    wind_pulses = 0;

    sample->wind_window_ms = now - wind_window_start;

    wind_window_start = now;

    irq_unlock(key);

    if (sample->wind_window_ms > 0) {

        sample->wind_frequency_millihz =
            (uint64_t)sample->wind_pulses * 1000000ULL /
            sample->wind_window_ms;

        /* 2.4 km/h per Hz = 2000/3 mm/s per Hz. */
        uint64_t denominator =
            3ULL * (uint64_t)sample->wind_window_ms;

        sample->wind_speed_mm_s =
            ((uint64_t)sample->wind_pulses * 2000000ULL +
             denominator / 2) / denominator;

    } else {

        sample->wind_status = -EAGAIN;
    }
}


/* ============================================================
 * Dynamic sampling interval
 * ============================================================ */

static int64_t get_sample_interval(void)
{
    uint8_t connection_count = ble_sensors_connection_count();

    if (connection_count > 0) {
        return BLE_SAMPLE_INTERVAL_MS;
    }

    return SAMPLE_INTERVAL_MS;
}


/*
 * Wait until the next sampling time.
 *
 * Check BLE connection count periodically.
 * If the connection state changes, recalculate
 * the next sampling deadline.
 */

static void wait_for_next_sample(
    int64_t start_ms,
    int64_t sample_interval_ms)
{
    int64_t next_sample_ms = start_ms + sample_interval_ms;

    while (1) {

        int64_t now = k_uptime_get();

        int64_t new_interval = get_sample_interval();

        /*
         * BLE connection state changed.
         * Recalculate the next sampling deadline.
         */

        if (new_interval != sample_interval_ms) {

            sample_interval_ms = new_interval;

            next_sample_ms = start_ms + sample_interval_ms;

            printk(
                "BLE connections: %u, sampling interval: %lld ms\n",
                ble_sensors_connection_count(),
                (long long)sample_interval_ms
            );
        }

        int64_t remaining = next_sample_ms - now;

        if (remaining <= 0) {
            break;
        }

        /*
         * Sleep for at most 1 second.
         * This allows us to detect BLE connection changes.
         */

        if (remaining > CONNECTION_POLL_INTERVAL_MS) {
            remaining = CONNECTION_POLL_INTERVAL_MS;
        }

        k_sleep(K_MSEC(remaining));
    }
}


/* ============================================================
 * Main
 * ============================================================ */

int main(void)
{
    printk("Renewable node: solar + temperature + reed anemometer\n");

    /* Initialize BLE */

    int ble_status = ble_sensors_init();

    if (ble_status) {
        printk(
            "BLE initialization failed: %d; sensor logging continues\n",
            ble_status
        );
    }

    /* Initialize sensors */

    int power_status = power_monitor_init();
    if (power_status) printk("5 V enable failed: %d\n", power_status);

    int wind_status = wind_init();

    int solar_status = solar_init();

    bool solar_usable = solar_status == 0;

    /* Initialize SD card */

    bool sd_ready = SDLogger_Init();

    /* SD logging schedule */

    int64_t next_log_ms = 0;

    bool saved = false;

    k_sleep(K_SECONDS(2));

    while (1) {

        int64_t start = k_uptime_get();

        SensorData sample = {
            .uptime_ms = start,
            .unix_ms = ble_sensors_unix_ms()
        };


        /* ====================================================
         * 1. Wind sensor
         * ==================================================== */

        power_monitor_sample(&sample);
        sample.wind_status = wind_status;

        if (!wind_status) {
            wind_sample(&sample);
        }


        /* ====================================================
         * 2. Solar sensor
         * ==================================================== */

        sample.solar_status =
            solar_usable ?
            solar_read(&sample.solar_irradiance) :
            solar_status;

        if (sample.solar_status == -EBUSY) {

            solar_usable = false;

            solar_status = -EBUSY;
        }


        /* ====================================================
         * 3. Temperature sensor
         * ==================================================== */

        sample.temperature_status = -ENODEV;

        if (device_is_ready(temperature_sensor)) {

            struct sensor_value temperature;

            sample.temperature_status =
                sensor_sample_fetch(temperature_sensor);

            if (!sample.temperature_status) {

                sample.temperature_status =
                    sensor_channel_get(
                        temperature_sensor,
                        SENSOR_CHAN_AMBIENT_TEMP,
                        &temperature
                    );

                if (!sample.temperature_status) {

                    sample.temperature_micro_c =
                        (int64_t)temperature.val1 * 1000000 +
                        temperature.val2;
                }
            }
        }


        /* ====================================================
         * 4. SD card logging
         *
         * Always log every 60 seconds.
         * Independent of BLE sampling interval.
         * ==================================================== */

        if (start >= next_log_ms) {

            if (!sd_ready) {
                sd_ready = SDLogger_Init();
            }

            saved = sd_ready && SDLogger_AppendLine(&sample);

            if (!saved) {
                sd_ready = false;
            }

            next_log_ms = start + LOG_INTERVAL_MS;

            printk(
                "SD logging: %s\n",
                saved ? "SUCCESS" : "FAILED"
            );
        }


        /* ====================================================
         * 5. BLE update
         *
         * Notify all subscribed BLE clients.
         * ==================================================== */

        ble_sensors_update(&sample, saved);


        /* ====================================================
         * 6. Debug output
         * ==================================================== */

        if (!sample.temperature_status) {
            int64_t magnitude = sample.temperature_micro_c;
            bool negative = magnitude < 0;
            if (negative) magnitude = -magnitude;
            printk("Temperature: %s%lld.%06lld C\n", negative ? "-" : "",
                   (long long)(magnitude / 1000000),
                   (long long)(magnitude % 1000000));
        } else {
            printk("Temperature: INVALID (error %d)\n", sample.temperature_status);
        }
        if (!sample.solar_status) {
            printk("Solar irradiance: %u W/m2\n", (unsigned)sample.solar_irradiance);
        } else {
            printk("Solar irradiance: INVALID (error %d)\n", sample.solar_status);
        }

        printk(
            "Time=%lld ms "
            "solar_status=%d "
            "temperature_status=%d "
            "wind_status=%d "
            "wind_pulses=%u "
            "wind_mHz=%llu "
            "wind_m_s=%llu.%03llu "
            "SD=%s\n",

            (long long)sample.uptime_ms,

            sample.solar_status,

            sample.temperature_status,

            sample.wind_status,

            (unsigned)sample.wind_pulses,

            (unsigned long long)sample.wind_frequency_millihz,

            (unsigned long long)(sample.wind_speed_mm_s / 1000),

            (unsigned long long)(sample.wind_speed_mm_s % 1000),

            saved ? "saved" : "FAILED"
        );


        /* ====================================================
         * 7. Dynamic sampling interval
         * ==================================================== */

        int64_t interval = get_sample_interval();

        printk(
            "BLE connections: %u | Next sampling interval: %lld ms\n",
            ble_sensors_connection_count(),
            (long long)interval
        );

        wait_for_next_sample(start, interval);
    }

    return 0;
}
