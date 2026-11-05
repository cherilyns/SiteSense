#include <stdint.h>
#include <ff.h>
#include "ble_sensors.h"

/* FAT has no timezone field. Store UTC, just like POWER.CSV's unix_ms.
 * No calendar time is available before the first phone sync of this boot.
 * Use FAT's minimum date then, rather than pretending the time is current.
 */
DWORD get_fattime(void)
{
    int64_t ms = ble_sensors_unix_ms();
    if (ms == 0) {
        return (1UL << 21) | (1UL << 16); /* 1980-01-01 */
    }

    uint64_t seconds = (uint64_t)ms / 1000;
    uint32_t days = seconds / 86400;
    uint32_t within_day = seconds % 86400;
    unsigned year = 1970;
    for (;;) {
        unsigned length = 365 +
            ((year % 4 == 0 && year % 100 != 0) || year % 400 == 0);
        if (days < length) break;
        days -= length;
        year++;
    }
    static const uint8_t month_days[] =
        {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    unsigned month = 0;
    for (; month < 11; month++) {
        unsigned length = month_days[month];
        if (month == 1 &&
            ((year % 4 == 0 && year % 100 != 0) || year % 400 == 0)) {
            length++;
        }
        if (days < length) break;
        days -= length;
    }
    return ((DWORD)(year - 1980) << 25) |
           ((DWORD)(month + 1) << 21) | ((DWORD)(days + 1) << 16) |
           ((DWORD)(within_day / 3600) << 11) |
           ((DWORD)((within_day / 60) % 60) << 5) |
           ((DWORD)(within_day % 60) / 2);
}
