#include "CPortlaneVault.h"
#ifdef __APPLE__
#include <CommonCrypto/CommonKeyDerivation.h>
int portlane_pbkdf2(const uint8_t *p,size_t n,const uint8_t *s,size_t sn,uint32_t r,uint8_t *k,size_t kn) {
    return CCKeyDerivationPBKDF(kCCPBKDF2,(const char *)p,n,s,sn,kCCPRFHmacAlgSHA256,r,k,kn);
}
#else
int portlane_pbkdf2(const uint8_t *p,size_t n,const uint8_t *s,size_t sn,uint32_t r,uint8_t *k,size_t kn) { return -1; }
#endif
