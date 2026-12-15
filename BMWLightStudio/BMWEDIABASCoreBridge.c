#include "BMWEDIABASCoreBridge.h"
#include "probe/ediabas.h"
#include "probe/results.h"
#include "ediabasx/prg.h"
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

struct bmw_probe_session {
    probe_ediabas_t *probe;
    probe_status_t status;
    char load_name[256];
    char job_name[128];
    char job_args[512];
    struct {
        int key;
        char value[256];
    } descriptions[1024];
    size_t description_count;
    int descriptions_loaded;
};

bmw_probe_session_t *bmw_probe_create(void) {
    probe_ediabas_host_t host;
    memset(&host, 0, sizeof(host));
    host.async = 1;
    host.caps = PROBE_CAP_ALL;
    bmw_probe_session_t *session = (bmw_probe_session_t *)calloc(1, sizeof(*session));
    if (!session) return NULL;
    session->probe = probe_ediabas_new(&host);
    if (!session->probe) { free(session); return NULL; }
    probe_ediabas_set_iface(session->probe, "OBD", 1);
    session->status = PROBE_DONE;
    return session;
}

void bmw_probe_destroy(bmw_probe_session_t *session) {
    if (!session) return;
    probe_ediabas_free(session->probe);
    free(session);
}

int bmw_probe_load_sgbd(bmw_probe_session_t *session, const char *name) {
    if (!session || !session->probe || !name) return PROBE_ERROR;
    snprintf(session->load_name, sizeof(session->load_name), "%s", name);
    session->status = probe_ediabas_load_sgbd(session->probe, session->load_name);
    return session->status;
}

int bmw_probe_exec(bmw_probe_session_t *session, const char *job, const char *args) {
    if (!session || !session->probe || !job) return PROBE_ERROR;
    snprintf(session->job_name, sizeof(session->job_name), "%s", job);
    snprintf(session->job_args, sizeof(session->job_args), "%s", args ? args : "");
    session->status = probe_ediabas_exec(session->probe, session->job_name, session->job_args, NULL, 0);
    return session->status;
}

int bmw_probe_resume(bmw_probe_session_t *session) {
    if (!session || !session->probe) return PROBE_ERROR;
    session->status = probe_ediabas_resume(session->probe);
    return session->status;
}

int bmw_probe_status(const bmw_probe_session_t *session) {
    return session ? session->status : PROBE_ERROR;
}

int bmw_probe_last_error(const bmw_probe_session_t *session) {
    return session && session->probe ? probe_ediabas_last_error(session->probe) : EDXN_ERR_TRANSPORT;
}

int bmw_probe_request_op(const bmw_probe_session_t *session) {
    return session && session->probe ? (int)probe_ediabas_req_op(session->probe) : PROBE_OP_NONE;
}
uint32_t bmw_probe_request_arg0(const bmw_probe_session_t *session) {
    return session && session->probe ? probe_ediabas_req_arg0(session->probe) : 0;
}
uint32_t bmw_probe_request_arg1(const bmw_probe_session_t *session) {
    return session && session->probe ? probe_ediabas_req_arg1(session->probe) : 0;
}
uint32_t bmw_probe_request_ms(const bmw_probe_session_t *session) {
    return session && session->probe ? probe_ediabas_req_ms(session->probe) : 0;
}
int bmw_probe_request_file_kind(const bmw_probe_session_t *session) {
    return session && session->probe ? (int)probe_ediabas_req_file_kind(session->probe) : PROBE_FILE_SGBD;
}
size_t bmw_probe_request_resp_cap(const bmw_probe_session_t *session) {
    return session && session->probe ? probe_ediabas_req_resp_cap(session->probe) : 0;
}
const uint8_t *bmw_probe_request_bytes(const bmw_probe_session_t *session, size_t *length) {
    if (!session || !session->probe) { if (length) *length = 0; return NULL; }
    return probe_ediabas_req_bytes(session->probe, length);
}

void bmw_probe_reply(bmw_probe_session_t *session, int error, uint32_t value,
                     const uint8_t *response, size_t response_length) {
    if (!session || !session->probe) return;
    probe_ediabas_reply(session->probe, error, value, response, response_length);
}
void bmw_probe_reply_file(bmw_probe_session_t *session, int error,
                          const uint8_t *data, size_t length) {
    if (!session || !session->probe) return;
    probe_ediabas_reply_file(session->probe, error, data, length);
}

static const edxn_prg_t *loaded_prg(const bmw_probe_session_t *session) {
    const edxn_ediabas_t *eb = session && session->probe ? probe_ediabas_vm(session->probe) : NULL;
    return eb ? eb->prg : NULL;
}
size_t bmw_probe_job_count(const bmw_probe_session_t *session) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg ? prg->job_count : 0;
}
const char *bmw_probe_job_name(const bmw_probe_session_t *session, size_t index) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg && index < prg->job_count ? prg->jobs[index].name : NULL;
}
size_t bmw_probe_job_arg_count(const bmw_probe_session_t *session, size_t index) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg && index < prg->job_count ? prg->jobs[index].arg_count : 0;
}
size_t bmw_probe_job_result_count(const bmw_probe_session_t *session, size_t index) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg && index < prg->job_count ? prg->jobs[index].result_count : 0;
}
size_t bmw_probe_table_count(const bmw_probe_session_t *session) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg ? prg->table_count : 0;
}

static int bmw_probe_description_callback(void *context, edxn_desc_key_t key,
                                          const char *value, size_t length) {
    bmw_probe_session_t *session = (bmw_probe_session_t *)context;
    if (session->description_count >= 1024) return 1;
    size_t index = session->description_count++;
    session->descriptions[index].key = (int)key;
    size_t copy_length = length < sizeof(session->descriptions[index].value) - 1
        ? length : sizeof(session->descriptions[index].value) - 1;
    if (copy_length) memcpy(session->descriptions[index].value, value, copy_length);
    session->descriptions[index].value[copy_length] = '\\0';
    return 0;
}

static void bmw_probe_load_descriptions(const bmw_probe_session_t *constant_session) {
    bmw_probe_session_t *session = (bmw_probe_session_t *)constant_session;
    if (session->descriptions_loaded) return;
    session->descriptions_loaded = 1;
    const edxn_prg_t *prg = loaded_prg(session);
    if (!prg) return;
    session->description_count = 0;
    (void)edxn_prg_describe(prg, bmw_probe_description_callback, session);
}

size_t bmw_probe_description_count(const bmw_probe_session_t *session) {
    if (!session) return 0;
    bmw_probe_load_descriptions(session);
    return session->description_count;
}
int bmw_probe_description_key(const bmw_probe_session_t *session, size_t index) {
    if (!session) return -1;
    bmw_probe_load_descriptions(session);
    return index < session->description_count ? session->descriptions[index].key : -1;
}
const char *bmw_probe_description_value(const bmw_probe_session_t *session, size_t index) {
    if (!session) return NULL;
    bmw_probe_load_descriptions(session);
    return index < session->description_count ? session->descriptions[index].value : NULL;
}
const char *bmw_probe_ecu_name(const bmw_probe_session_t *session) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg ? prg->metadata.ecu : NULL;
}
const char *bmw_probe_origin(const bmw_probe_session_t *session) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg ? prg->metadata.origin : NULL;
}
const char *bmw_probe_revision(const bmw_probe_session_t *session) {
    const edxn_prg_t *prg = loaded_prg(session);
    return prg ? prg->metadata.revision : NULL;
}
size_t bmw_probe_export_results(const bmw_probe_session_t *session, uint8_t *buffer, size_t capacity) {
    return session && session->probe ? probe_ediabas_export_results(session->probe, buffer, capacity) : 0;
}
