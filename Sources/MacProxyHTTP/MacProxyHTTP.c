#include "MacProxyHTTP.h"
#include <curl/curl.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

struct TVProxyTransfer {
    atomic_bool cancelled;
    bool overflow;
    uint8_t *bytes;
    size_t count;
    size_t capacity;
};

static pthread_once_t once = PTHREAD_ONCE_INIT;
static CURLcode initialized = CURLE_FAILED_INIT;
static void initialize(void) { initialized = curl_global_init(CURL_GLOBAL_DEFAULT); }

TVProxyTransfer *tv_proxy_create(void) {
    TVProxyTransfer *transfer = calloc(1, sizeof(TVProxyTransfer));
    if (transfer) atomic_init(&transfer->cancelled, false);
    return transfer;
}

void tv_proxy_cancel(TVProxyTransfer *transfer) { atomic_store(&transfer->cancelled, true); }

void tv_proxy_destroy(TVProxyTransfer *transfer) {
    free(transfer->bytes);
    free(transfer);
}

static int progress(void *context, curl_off_t a, curl_off_t b, curl_off_t c, curl_off_t d) {
    return atomic_load(&((TVProxyTransfer *)context)->cancelled);
}

static size_t receive(char *data, size_t size, size_t count, void *context) {
    TVProxyTransfer *transfer = context;
    const size_t limit = 24 * 1024 * 1024;
    if (size && count > (limit - transfer->count) / size) {
        transfer->overflow = true;
        return 0;
    }
    const size_t length = size * count;
    if (!length || atomic_load(&transfer->cancelled)) return 0;
    if (transfer->count + length > transfer->capacity) {
        size_t capacity = transfer->capacity ? transfer->capacity : 16384;
        while (capacity < transfer->count + length) capacity *= 2;
        if (capacity > limit) capacity = limit;
        uint8_t *bytes = realloc(transfer->bytes, capacity);
        if (!bytes) return 0;
        transfer->bytes = bytes;
        transfer->capacity = capacity;
    }
    memcpy(transfer->bytes + transfer->count, data, length);
    transfer->count += length;
    return length;
}

static bool append(struct curl_slist **list, const char *field) {
    struct curl_slist *next = curl_slist_append(*list, field);
    if (!next) return false;
    *list = next;
    return true;
}

// URLSession can bypass even an explicitly selected proxy on loopback. Use
// one isolated macOS libcurl handle per transfer, including for local HTTP.
TVProxyResult tv_proxy_send(TVProxyTransfer *transfer, const char *proxy, const char *user, const char *password,
                            const char *method, const char *url, const char *authorization,
                            const uint8_t *body, size_t bodyLength, TVProxyResponse *response) {
    if (pthread_once(&once, initialize) || initialized != CURLE_OK || !*proxy) return TVProxySetupFailed;
    if (atomic_load(&transfer->cancelled)) return TVProxyCancelled;
    CURL *client = curl_easy_init();
    if (!client) return TVProxySetupFailed;
    TVProxyResult result = TVProxySetupFailed;
    struct curl_slist *headers = NULL;
    if (!append(&headers, "Accept-Encoding: identity") || !append(&headers, "Expect:")) goto done;
    if (*authorization && !append(&headers, authorization)) goto done;
#define SET(option, value) if (curl_easy_setopt(client, option, value) != CURLE_OK) goto done
    SET(CURLOPT_URL, url);
    SET(CURLOPT_CUSTOMREQUEST, method);
    SET(CURLOPT_FOLLOWLOCATION, 0L);
    SET(CURLOPT_SSL_VERIFYPEER, 1L);
    SET(CURLOPT_SSL_VERIFYHOST, 2L);
    SET(CURLOPT_NOSIGNAL, 1L);
    SET(CURLOPT_TIMEOUT, 30L);
    SET(CURLOPT_PROXY, proxy);
    SET(CURLOPT_NOPROXY, "");
    // A reused connection after a proxy challenge can trigger an internal
    // retry on EOF. Only the account worker may decide to replay a POST.
    SET(CURLOPT_FRESH_CONNECT, 1L);
    SET(CURLOPT_FORBID_REUSE, 1L);
    SET(CURLOPT_HEADEROPT, (long)CURLHEADER_SEPARATE);
    if (*user) {
        SET(CURLOPT_PROXYUSERNAME, user);
        SET(CURLOPT_PROXYPASSWORD, password);
        SET(CURLOPT_PROXYAUTH, (long)(CURLAUTH_BASIC | CURLAUTH_DIGEST | CURLAUTH_NTLM));
    }
    if (body) {
        if (!append(&headers, "Content-Type: application/json; charset=utf-8")) goto done;
        SET(CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)bodyLength);
        SET(CURLOPT_POSTFIELDS, body);
    }
    SET(CURLOPT_HTTPHEADER, headers);
    SET(CURLOPT_WRITEFUNCTION, receive);
    SET(CURLOPT_WRITEDATA, transfer);
    SET(CURLOPT_XFERINFOFUNCTION, progress);
    SET(CURLOPT_XFERINFODATA, transfer);
    SET(CURLOPT_NOPROGRESS, 0L);
#undef SET
    CURLcode code = curl_easy_perform(client);
    long connection = 0;
    curl_off_t retry = 0;
    curl_easy_getinfo(client, CURLINFO_RESPONSE_CODE, &response->status);
    curl_easy_getinfo(client, CURLINFO_HTTP_CONNECTCODE, &connection);
    curl_easy_getinfo(client, CURLINFO_RETRY_AFTER, &retry);
    response->retryAfter = (long)retry;
    response->bytes = transfer->bytes;
    response->count = transfer->count;
    if (atomic_load(&transfer->cancelled)) result = TVProxyCancelled;
    else if (transfer->overflow) result = TVProxyTooLarge;
    else if (connection == 407) { response->status = 407; result = TVProxySuccess; }
    else if (code == CURLE_OK) result = TVProxySuccess;
    else if (code == CURLE_OPERATION_TIMEDOUT) result = TVProxyTimedOut;
    else if (code == CURLE_GOT_NOTHING || code == CURLE_PARTIAL_FILE || code == CURLE_RECV_ERROR) result = TVProxyLost;
    else result = TVProxyUnavailable;
done:
    curl_easy_cleanup(client);
    curl_slist_free_all(headers);
    return result;
}
