#ifndef TASKOVSKY_MAC_PROXY_HTTP
#define TASKOVSKY_MAC_PROXY_HTTP

#include <stddef.h>
#include <stdint.h>

typedef struct TVProxyTransfer TVProxyTransfer;
typedef struct {
    long status;
    long retryAfter;
    const uint8_t *bytes;
    size_t count;
} TVProxyResponse;

typedef enum {
    TVProxySuccess, TVProxyUnavailable, TVProxyTimedOut, TVProxyLost,
    TVProxyCancelled, TVProxyTooLarge, TVProxySetupFailed
} TVProxyResult;

TVProxyTransfer *tv_proxy_create(void);
void tv_proxy_cancel(TVProxyTransfer *transfer);
void tv_proxy_destroy(TVProxyTransfer *transfer);
TVProxyResult tv_proxy_send(TVProxyTransfer *transfer, const char *proxy, const char *user, const char *password,
                            const char *method, const char *url, const char *authorization,
                            const uint8_t *body, size_t bodyLength, TVProxyResponse *response);

#endif
