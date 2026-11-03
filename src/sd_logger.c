#include "sd_logger.h"
#include "storage.h"
#include <stdio.h>
#include <inttypes.h>

/* Separate filename avoids mixing with the original demo CSV schema. */
#define LOG_FILE "POWER.CSV"
bool SDLogger_Init(void)
{
    if (!Storage_Init()) return false;
    if (!Storage_Exists(LOG_FILE)) {
        const char header[] = "unix_ms,uptime_ms,solar_irradiance_wm2,temperature_c,solar_status,temperature_status,wind_pulses,wind_window_ms,wind_frequency_hz,wind_speed_m_s,wind_status,solar_voltage_v,battery_voltage_v,solar_voltage_status,battery_voltage_status\n";
        return Storage_Append(LOG_FILE, header, sizeof(header) - 1);
    }
    return true;
}
bool SDLogger_AppendLine(const SensorData *data)
{
    if (!data) return false;
    char solar[16] = "", temp[32] = "", wind[80] = "", line[384];
    if (!data->solar_status) {
        snprintf(solar, sizeof(solar), "%u", (unsigned)data->solar_irradiance);
    }
    if (!data->temperature_status) {
        int64_t value = data->temperature_micro_c;
        uint64_t magnitude = value < 0 ? (uint64_t)-value : (uint64_t)value;
        snprintf(temp, sizeof(temp), "%s%" PRIu64 ".%06" PRIu64,
                 value < 0 ? "-" : "", magnitude / 1000000, magnitude % 1000000);
    }
    if (!data->wind_status) {
        snprintf(wind, sizeof(wind), "%" PRIu32 ",%" PRId64 ",%" PRIu64 ".%03" PRIu64 ",%" PRIu64 ".%03" PRIu64,
                 data->wind_pulses, data->wind_window_ms,
                 data->wind_frequency_millihz / 1000, data->wind_frequency_millihz % 1000,
                 data->wind_speed_mm_s / 1000, data->wind_speed_mm_s % 1000);
    } else {
        snprintf(wind, sizeof(wind), ",,,");
    }
    char panel[20] = "", battery[20] = "";
    if (!data->solar_voltage_status)
        snprintf(panel, sizeof(panel), "%ld.%03ld", (long)(data->solar_mv / 1000), (long)(data->solar_mv % 1000));
    if (!data->battery_voltage_status)
        snprintf(battery, sizeof(battery), "%ld.%03ld", (long)(data->battery_mv / 1000), (long)(data->battery_mv % 1000));
    int n = snprintf(line, sizeof(line), "%" PRId64 ",%" PRId64 ",%s,%s,%d,%d,%s,%d,%s,%s,%d,%d\n",
                     data->unix_ms, data->uptime_ms, solar, temp, data->solar_status, data->temperature_status, wind, data->wind_status, panel, battery, data->solar_voltage_status, data->battery_voltage_status);
    return n > 0 && (size_t)n < sizeof(line) && Storage_Append(LOG_FILE, line, n);
}
