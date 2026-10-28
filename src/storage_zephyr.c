
#include <zephyr/kernel.h>
#include <zephyr/fs/fs.h>
#include <zephyr/storage/disk_access.h>
#include <zephyr/sys/printk.h>

#include <ff.h>
#include <stdio.h>
#include <stdbool.h>
#include <string.h>

#include "storage.h"

#define MOUNT_POINT "/SD:"
#define MAX_PATH_LENGTH 128

static FATFS fat_fs;
static bool ready = false;

static struct fs_mount_t mp = {
    .type = FS_FATFS,
    .mnt_point = MOUNT_POINT,
    .fs_data = &fat_fs,
    .flags = FS_MOUNT_FLAG_USE_DISK_ACCESS |
             FS_MOUNT_FLAG_NO_FORMAT,
};

static bool make_path(const char *filename,
                      char *path,
                      size_t capacity)
{
    if (!filename || filename[0] == '\0') {
        return false;
    }

    int n = snprintf(path, capacity,
                     "%s/%s", MOUNT_POINT, filename);

    return n > 0 && (size_t)n < capacity;
}

bool Storage_Init(void)
{
    if (ready) {
        return true;
    }

    int ret = fs_mount(&mp);

    if (ret != 0) {
        printk("SD mount failed: %d\n", ret);
        return false;
    }

    ready = true;
    printk("SD mounted successfully\n");
    return true;
}

bool Storage_Exists(const char *filename)
{
    if (!ready) {
        return false;
    }

    char path[MAX_PATH_LENGTH];

    if (!make_path(filename, path, sizeof(path))) {
        return false;
    }

    struct fs_dirent entry;

    int ret = fs_stat(path, &entry);

    return ret == 0 &&
           entry.type == FS_DIR_ENTRY_FILE;
}

bool Storage_Append(const char *filename,
                    const char *data,
                    size_t length)
{
    if (!ready || !filename || !data) {
        return false;
    }

    char path[MAX_PATH_LENGTH];

    if (!make_path(filename, path, sizeof(path))) {
        return false;
    }

    struct fs_file_t file;
    fs_file_t_init(&file);

    int ret = fs_open(&file, path,
        FS_O_CREATE | FS_O_WRITE | FS_O_APPEND);

    if (ret != 0) {
        printk("Open failed: %d\n", ret);
        return false;
    }

    ssize_t written = fs_write(&file, data, length);

    bool success = written >= 0 &&
                   (size_t)written == length;

    if (success) {
        success = (fs_sync(&file) == 0);
    }

    if (fs_close(&file) != 0) {
        success = false;
    }

    return success;
}
