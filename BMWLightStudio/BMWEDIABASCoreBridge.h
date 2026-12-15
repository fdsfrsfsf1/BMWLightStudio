#ifndef BMW_EDIABAS_CORE_BRIDGE_H
#define BMW_EDIABAS_CORE_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

typedef struct bmw_probe_session bmw_probe_session_t;

bmw_probe_session_t *bmw_probe_create(void);
void bmw_probe_destroy(bmw_probe_session_t *session);

int bmw_probe_load_sgbd(bmw_probe_session_t *session, const char *name);
int bmw_probe_exec(bmw_probe_session_t *session, const char *job, const char *args);
int bmw_probe_resume(bmw_probe_session_t *session);
int bmw_probe_status(const bmw_probe_session_t *session);
int bmw_probe_last_error(const bmw_probe_session_t *session);

int bmw_probe_request_op(const bmw_probe_session_t *session);
uint32_t bmw_probe_request_arg0(const bmw_probe_session_t *session);
uint32_t bmw_probe_request_arg1(const bmw_probe_session_t *session);
uint32_t bmw_probe_request_ms(const bmw_probe_session_t *session);
int bmw_probe_request_file_kind(const bmw_probe_session_t *session);
size_t bmw_probe_request_resp_cap(const bmw_probe_session_t *session);
const uint8_t *bmw_probe_request_bytes(const bmw_probe_session_t *session, size_t *length);

void bmw_probe_reply(bmw_probe_session_t *session, int error, uint32_t value,
                     const uint8_t *response, size_t response_length);
void bmw_probe_reply_file(bmw_probe_session_t *session, int error,
                          const uint8_t *data, size_t length);

size_t bmw_probe_job_count(const bmw_probe_session_t *session);
const char *bmw_probe_job_name(const bmw_probe_session_t *session, size_t index);
size_t bmw_probe_job_arg_count(const bmw_probe_session_t *session, size_t index);
size_t bmw_probe_job_result_count(const bmw_probe_session_t *session, size_t index);
size_t bmw_probe_table_count(const bmw_probe_session_t *session);
size_t bmw_probe_description_count(const bmw_probe_session_t *session);
int bmw_probe_description_key(const bmw_probe_session_t *session, size_t index);
const char *bmw_probe_description_value(const bmw_probe_session_t *session, size_t index);
const char *bmw_probe_ecu_name(const bmw_probe_session_t *session);
const char *bmw_probe_origin(const bmw_probe_session_t *session);
const char *bmw_probe_revision(const bmw_probe_session_t *session);

size_t bmw_probe_export_results(const bmw_probe_session_t *session, uint8_t *buffer, size_t capacity);

#endif
