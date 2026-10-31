#ifndef STORAGE_H
#define STORAGE_H
#include <stdbool.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif

// this is the cross-platform storage interface for the project. It provides functions to initialize storage, check if a file exists, and append data to a file.
int Storage_Read(const char *filename, size_t offset, void *data, size_t capacity);
bool Storage_Init(void);
bool Storage_Exists(const char *filename);
bool Storage_Append(const char *filename, const char *data, size_t length);
#ifdef __cplusplus
}
#endif
#endif
