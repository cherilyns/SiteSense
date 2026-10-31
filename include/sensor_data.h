#pragma once
#include <stdint.h>
typedef struct {
    int64_t uptime_ms;
    int64_t unix_ms; /* UTC milliseconds; zero until phone clock synchronization. */
    uint16_t solar_irradiance;
    int64_t temperature_micro_c;
    uint32_t wind_pulses;
    int64_t wind_window_ms;
    uint64_t wind_frequency_millihz;
    uint64_t wind_speed_mm_s; /* SparkFun: 1 closure/s = 2.4 km/h. */
    int wind_status;
    int solar_status;
    int temperature_status;
} SensorData;
