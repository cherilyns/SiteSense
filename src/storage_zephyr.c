
#include <zephyr/kernel.h>
#include <zephyr/fs/fs.h>
#include <zephyr/sys/printk.h>
#include <zephyr/storage/disk_access.h>

#include <ff.h>
#include <stdio.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "storage.h"

#define MOUNT_POINT "/SD:"
#define MAX_PATH_LENGTH 128
#define READ_AHEAD_BYTES 4096

K_MUTEX_DEFINE(storage_lock);
static FATFS fat_fs;
static bool ready = false;
/* Appends leave cached bytes intact. Refill when a read crosses the cached
 * range so a previously cached tail does not hide newly appended bytes.
 */
static char read_ahead_name[MAX_PATH_LENGTH];
static uint8_t read_ahead[READ_AHEAD_BYTES];
static size_t read_ahead_offset;
static size_t read_ahead_length;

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

static bool storage_init(void)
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

static bool storage_exists(const char *filename)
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

static bool storage_append(const char *filename,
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
        printk("SD open failed: %d\n", ret);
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

/* Serialize all FAT operations between the sampling and Bluetooth threads. */
bool Storage_Init(void)
{
    k_mutex_lock(&storage_lock, K_FOREVER);
    bool result = storage_init();
    k_mutex_unlock(&storage_lock);
    return result;
}
bool Storage_Exists(const char *name)
{
    k_mutex_lock(&storage_lock, K_FOREVER);
    bool result = storage_exists(name);
    k_mutex_unlock(&storage_lock);
    return result;
}
bool Storage_Append(const char *name, const char *data, size_t length)
{
    k_mutex_lock(&storage_lock, K_FOREVER);
    bool result = storage_append(name, data, length);
    k_mutex_unlock(&storage_lock);
    return result;
}
int Storage_Read(const char *name, size_t offset, void *data, size_t capacity)
{
    k_mutex_lock(&storage_lock, K_FOREVER);
    char path[MAX_PATH_LENGTH];
    int result = -EIO;
    struct fs_file_t file;
    fs_file_t_init(&file);
    if (ready && make_path(name, path, sizeof(path))) {
        if (capacity <= sizeof(read_ahead)) {
            size_t relative = offset >= read_ahead_offset
                                  ? offset - read_ahead_offset
                                  : sizeof(read_ahead);

            if (strcmp(path, read_ahead_name) == 0 &&
                relative <= read_ahead_length &&
                capacity <= read_ahead_length - relative) {
                memcpy(data, read_ahead + relative, capacity);
                k_mutex_unlock(&storage_lock);
                return capacity;
            }
        }

        result = fs_open(&file, path, FS_O_READ);
        if (!result) {
            result = fs_seek(&file, offset, FS_SEEK_SET);
            if (!result) {
                if (capacity <= sizeof(read_ahead)) {
                    read_ahead_length = 0;
                    result = fs_read(&file, read_ahead, sizeof(read_ahead));
                    if (result > 0) {
                        read_ahead_offset = offset;
                        read_ahead_length = result;
                        strcpy(read_ahead_name, path);
                        if ((size_t)result > capacity) result = capacity;
                        memcpy(data, read_ahead, result);
                    }
                } else {
                    result = fs_read(&file, data, capacity);
                }
            }
            int close_result = fs_close(&file);
            if (close_result && result >= 0) {
                read_ahead_length = 0;
                result = close_result;
            }
        }
    }
    k_mutex_unlock(&storage_lock);
    return result;
}
