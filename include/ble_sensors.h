#pragma once
#include <stdbool.h>
#include <stdint.h>
#include "sensor_data.h"

int ble_sensors_init(void);
uint8_t ble_sensors_connection_count(void);
void ble_sensors_update(const SensorData *sample, bool sd_saved);

int64_t ble_sensors_unix_ms(void);
