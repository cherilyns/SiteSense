/* Host test: gcc -std=c99 -Wall -Wextra -Werror -Iinclude src/sd_logger.c tests/logger_test.c -o build/logger_test.exe */
#include "sd_logger.h"
#include <assert.h>
#include <string.h>
#include <stddef.h>
static char output[512];
static char last_name[32];
static unsigned headers;
static bool present, mount_ok = true, append_ok = true;
bool Storage_Init(void) { return mount_ok; }
bool Storage_Exists(const char *name) { assert(strlen(name) <= 12); return present; }
bool Storage_Append(const char *name, const char *data, size_t length)
{
    strcpy(last_name, name);
    if (!strncmp(data, "unix_ms,", 8)) headers++;
    assert(length < sizeof(output));
    memcpy(output, data, length);
    output[length] = 0;
    return append_ok;
}
int main(void)
{
    assert(SDLogger_Init());
    assert(headers == 0);
    present = true;
    output[0] = 0;
    assert(SDLogger_Init() && !output[0]);
    SensorData data = {.uptime_ms = 1234567890123LL, .solar_irradiance = 65535,
                       .temperature_micro_c = -62500};
    present = false;
    assert(SDLogger_AppendLine(&data));
    assert(headers == 1 && !strcmp(last_name, "UNDATED.CSV"));
    present = true;
    assert(!strcmp(output, "0,1234567890123,65535,-0.062500,0,0,0,0,0.000,0.000,0,0.000,0.000,0,0\n"));
    data.unix_ms = 1793404800000LL;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, "1793404800000,1234567890123,"));
    char previous[32];
    strcpy(previous, last_name);
    data.unix_ms += 3599999;
    assert(SDLogger_AppendLine(&data));
    assert(!strcmp(previous, last_name));
    data.unix_ms++;
    assert(SDLogger_AppendLine(&data));
    assert(strcmp(previous, last_name));

    data.unix_ms = 0;
    data.temperature_micro_c = -10125000;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, ",-10.125000,0,0,0,0,0.000,0.000,0,0.000,0.000,0,0\n"));
    data.temperature_micro_c = 23562500;
    data.solar_status = -5;
    assert(SDLogger_AppendLine(&data));
    assert(!strcmp(output, "0,1234567890123,,23.562500,-5,0,0,0,0.000,0.000,0,0.000,0.000,0,0\n"));
    data.temperature_status = -19;
    assert(SDLogger_AppendLine(&data));
    assert(!strcmp(output, "0,1234567890123,,,-5,-19,0,0,0.000,0.000,0,0.000,0.000,0,0\n"));
    data.wind_pulses = 25;
    data.wind_window_ms = 10000;
    data.wind_frequency_millihz = 2500;
    data.wind_speed_mm_s = 1667;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, ",25,10000,2.500,1.667,0,0.000,0.000,0,0\n"));
    data.wind_status = -19;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, ",-5,-19,,,,,-19,0.000,0.000,0,0\n"));
    data.solar_mv = 20040;
    data.battery_mv = 7400;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, ",20.040,7.400,0,0\n"));
    data.solar_voltage_status = -5;
    assert(SDLogger_AppendLine(&data));
    assert(strstr(output, ",,7.400,-5,0\n"));
    assert(!SDLogger_AppendLine(NULL));
    append_ok = false;
    assert(!SDLogger_AppendLine(&data));
    mount_ok = false;
    assert(!SDLogger_Init());
    return 0;
}
