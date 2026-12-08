#include <stddef.h>
#include <stdint.h>
int portlane_pbkdf2(const uint8_t *password, size_t length, const uint8_t *salt, size_t salt_length, uint32_t rounds, uint8_t *key, size_t key_length);
