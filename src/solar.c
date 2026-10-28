#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/drivers/uart.h>
#include <zephyr/sys/printk.h>
#include <stdint.h>
#include <errno.h>
#include "solar.h"

static const struct device *sensor_uart =
    DEVICE_DT_GET(DT_NODELABEL(uart1));
static const struct device *gpio =
    DEVICE_DT_GET(DT_NODELABEL(gpio0));

#define RTS_PIN 24 /* E73 / SiteSense: P0.24 drives DE and active-low RE. */

static uint8_t request[] =
    {0x01, 0x03, 0x00, 0x00, 0x00, 0x01, 0x84, 0x0A};

static uint8_t rx_buffer[32];
static size_t received;

K_SEM_DEFINE(rx_finished, 0, 1);

static uint16_t modbus_crc(const uint8_t *data, size_t len)
{
    uint16_t crc = 0xFFFF;

    for (size_t i = 0; i < len; i++) {
        crc ^= data[i];
        for (int bit = 0; bit < 8; bit++) {
            crc = (crc & 1) ?
                (crc >> 1) ^ 0xA001 : crc >> 1;
        }
    }
    return crc;
}

static void uart_event(const struct device *dev,
                       struct uart_event *event,
                       void *user_data)
{
    ARG_UNUSED(dev);
    ARG_UNUSED(user_data);

    switch (event->type) {
    case UART_TX_DONE:
    case UART_TX_ABORTED:
        gpio_pin_set(gpio, RTS_PIN, 0);
        break;

    case UART_RX_RDY:
        received = event->data.rx.offset + event->data.rx.len;
        break;

    case UART_RX_DISABLED:
        k_sem_give(&rx_finished);
        break;

    default:
        break;
    }
}

int solar_init(void)
{
    if (!device_is_ready(sensor_uart) || !device_is_ready(gpio)) {
        printk("ERROR: UART or GPIO not ready\n");
        return -ENODEV;
    }

    int err = gpio_pin_configure(gpio, RTS_PIN,
                                 GPIO_OUTPUT_INACTIVE);
    if (err) {
        printk("GPIO setup failed: %d\n", err);
        return err;
    }

    err = uart_callback_set(sensor_uart, uart_event, NULL);
    if (err) {
        printk("UART callback setup failed: %d\n", err);
        return err;
    }

    return 0;
}

int solar_read(uint16_t *value)
{
    int err;
    received = 0;
    k_sem_reset(&rx_finished);
    gpio_pin_set(gpio, RTS_PIN, 1);
    err = uart_rx_enable(sensor_uart, rx_buffer, sizeof(rx_buffer), 20000);
    if (err) {
        gpio_pin_set(gpio, RTS_PIN, 0);
        return err;
    }
    err = uart_tx(sensor_uart, request, sizeof(request), 100000);
    if (err) {
        gpio_pin_set(gpio, RTS_PIN, 0);
    }
    k_sleep(K_MSEC(500));
    uart_rx_disable(sensor_uart);
    if (k_sem_take(&rx_finished, K_SECONDS(1))) {
        /* Buffer ownership is uncertain: never reuse it until reboot. */
        return -EBUSY;
    }
    if (err) {
        return err;
    }
    if (received != 7 || rx_buffer[0] != 1 || rx_buffer[1] != 3 ||
        rx_buffer[2] != 2) {
        return -EIO;
    }
    uint16_t crc = (uint16_t)rx_buffer[5] | ((uint16_t)rx_buffer[6] << 8);
    if (modbus_crc(rx_buffer, 5) != crc) {
        return -EBADMSG;
    }
    *value = ((uint16_t)rx_buffer[3] << 8) | rx_buffer[4];
    return 0;
}
