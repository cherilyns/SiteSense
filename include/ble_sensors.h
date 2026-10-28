#pragma once
#include <stdbool.h>
#include "sensor_data.h"

int ble_sensors_init(void);
void ble_sensors_update(const SensorData *sample, bool sd_saved);
