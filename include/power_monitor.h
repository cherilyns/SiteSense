#pragma once
#include "sensor_data.h"
int power_monitor_init(void);
void power_monitor_sample(SensorData *sample);
