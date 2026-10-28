#pragma once
#include <stdbool.h>
#include "sensor_data.h"
bool SDLogger_Init(void);
bool SDLogger_AppendLine(const SensorData *data);
