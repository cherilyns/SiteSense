#include "power_monitor.h"
#include <zephyr/drivers/adc.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/kernel.h>
#include <zephyr/sys/printk.h>
#include <errno.h>

static const struct gpio_dt_spec enable = GPIO_DT_SPEC_GET(DT_NODELABEL(ldo_5v), gpios);
static const struct adc_dt_spec inputs[] = {
    ADC_DT_SPEC_GET_BY_IDX(DT_PATH(zephyr_user), 0),
    ADC_DT_SPEC_GET_BY_IDX(DT_PATH(zephyr_user), 1),
};
static int input_status[2];
static int enable_status;
static bool enable_high;

#define SOLAR_ENABLE_MV 10000
#define SOLAR_DISABLE_MV 2000

int power_monitor_init(void)
{
    /* Start off; valid solar readings control the rail with hysteresis. */
    int err = gpio_is_ready_dt(&enable) ?
        gpio_pin_configure_dt(&enable, GPIO_OUTPUT_INACTIVE) : -ENODEV;
    enable_status = err;
    if (!err) {
        enable_high = false;
        printk("Solar control: P1.02=LOW (OFF, startup); HIGH at >=10 V, LOW at <=2 V\n");
    }
    for (size_t i = 0; i < ARRAY_SIZE(inputs); ++i) {
        input_status[i] = adc_is_ready_dt(&inputs[i]) ?
            adc_channel_setup_dt(&inputs[i]) : -ENODEV;
    }
    if (!err) k_sleep(K_MSEC(100));
    return err;
}

static int read_voltage(size_t index, int32_t *result, int32_t top, int32_t bottom)
{
    if (input_status[index]) return input_status[index];
    int16_t raw;
    struct adc_sequence sequence = { .buffer = &raw, .buffer_size = sizeof(raw),
                                     .calibrate = true };
    int err = adc_sequence_init_dt(&inputs[index], &sequence);
    if (!err) err = adc_read_dt(&inputs[index], &sequence);
    if (err) return err;
    /* Do not report a clipped ADC input as a valid source voltage. */
    if (raw >= 4095) return -ERANGE;
    int32_t mv = raw < 0 ? 0 : raw;
    err = adc_raw_to_millivolts_dt(&inputs[index], &mv);
    if (!err) *result = ((int64_t)mv * (top + bottom) + bottom / 2) / bottom;
    return err;
}

void power_monitor_sample(SensorData *sample)
{
    sample->battery_voltage_status = read_voltage(0, &sample->battery_mv, 150000, 100000);
    sample->solar_voltage_status = read_voltage(1, &sample->solar_mv, 270000, 30100);

    if (sample->battery_voltage_status) {
        printk("Battery: INVALID (read failed: %d)\n",
               sample->battery_voltage_status);
    } else {
        printk("Battery: %ld.%03ld V\n",
               (long)(sample->battery_mv / 1000),
               (long)(sample->battery_mv % 1000));
    }

    if (sample->solar_voltage_status) {
        printk("Solar voltage read failed: %d; P1.02=%s (unchanged)\n",
               sample->solar_voltage_status,
               enable_status ? "UNKNOWN" : (enable_high ? "HIGH" : "LOW"));
        printk("Sensor's 5 V supply: %s (enable command; held)\n",
               enable_status ? "UNKNOWN" : (enable_high ? "ON" : "OFF"));
        return;
    }

    printk("Solar voltage: %ld.%03ld V\n",
           (long)(sample->solar_mv / 1000),
           (long)(sample->solar_mv % 1000));
    if (enable_status) {
        printk("Solar control unavailable: P1.02 setup failed: %d\n", enable_status);
        printk("Sensor's 5 V supply: UNKNOWN (enable unavailable)\n");
        return;
    }

    /* Failed readings and 2 V < voltage < 10 V preserve the output. */
    if (!sample->solar_voltage_status && !enable_status) {
        int err = 0;
        bool next_high = enable_high;
        const char *reason = "2 V < voltage < 10 V; hold";

        if (sample->solar_mv >= SOLAR_ENABLE_MV) {
            next_high = true;
            reason = "voltage >= 10 V";
            err = gpio_pin_set_dt(&enable, 1);
        } else if (sample->solar_mv <= SOLAR_DISABLE_MV) {
            next_high = false;
            reason = "voltage <= 2 V";
            err = gpio_pin_set_dt(&enable, 0);
        }
        if (err) {
            printk("Solar 5 V enable update failed: %d\n", err);
            printk("Sensor's 5 V supply: UNKNOWN (enable update failed)\n");
        } else {
            printk("Solar control: P1.02=%s (%s); %s; %s\n",
                   next_high ? "HIGH" : "LOW",
                   next_high ? "ON" : "OFF", reason,
                   next_high != enable_high ? "switched" : "unchanged");
            enable_high = next_high;
            printk("Sensor's 5 V supply: %s (enable command)\n",
                   enable_high ? "ON" : "OFF");
        }
    }
}
