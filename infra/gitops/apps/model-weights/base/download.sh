#!/bin/sh
# Download the model file to /models and verify its sha256. Fails closed.
# Runs in the Job container (busybox sh, curl). Settings come from the environment.
set -eu

: "${MODEL_FILE:?MODEL_FILE is not set}"
: "${MODEL_SHA256:?MODEL_SHA256 is not set}"
: "${SOURCE_TYPE:?SOURCE_TYPE is not set}"

fail() {
  echo "ERROR: $1" >&2
  exit 1
}

# Fail closed on the placeholder and on anything that is not a sha256.
if [ "${#MODEL_SHA256}" -ne 64 ]; then
  fail "MODEL_SHA256 is not a 64-character sha256 (placeholder?). Fill it in model-weights-config, see docs/model-weights.md."
fi
case "$MODEL_SHA256" in
  *[!0-9a-f]*) fail "MODEL_SHA256 must be lowercase hex." ;;
esac
case "$MODEL_FILE" in
  */* | .*) fail "MODEL_FILE must be a plain file name." ;;
esac

dest="/models/${MODEL_FILE}"
partial="/models/.${MODEL_FILE}.partial"

verify() {
  echo "${MODEL_SHA256}  $1" | sha256sum -c - >/dev/null 2>&1
}

# Restartable: a finished, correct file means there is nothing to do.
if [ -f "$dest" ] && verify "$dest"; then
  echo "${MODEL_FILE} is already present and matches the expected sha256."
  exit 0
fi
rm -f "$partial"

case "$SOURCE_TYPE" in
  huggingface)
    : "${HF_URL:?HF_URL is not set}"
    echo "Downloading ${MODEL_FILE} from Hugging Face."
    curl --fail --silent --show-error --location --proto '=https' \
      --connect-timeout 30 --retry 3 --retry-delay 5 \
      --output "$partial" "$HF_URL"
    ;;
  blob)
    : "${BLOB_URL:?BLOB_URL is not set (ConfigMap model-weights-azure)}"
    : "${AZURE_CLIENT_ID:?AZURE_CLIENT_ID is not set (ConfigMap model-weights-azure)}"
    : "${AZURE_TENANT_ID:?AZURE_TENANT_ID is not set (workload identity webhook)}"
    : "${AZURE_FEDERATED_TOKEN_FILE:?AZURE_FEDERATED_TOKEN_FILE is not set (workload identity webhook)}"
    authority="${AZURE_AUTHORITY_HOST:-https://login.microsoftonline.com/}"
    echo "Requesting a storage token with workload identity."
    # Exchange the projected service account token for an Entra token. The token is
    # kept in a file under /tmp and is never printed.
    curl --fail --silent --show-error --proto '=https' --connect-timeout 30 \
      --request POST \
      --data-urlencode "client_id=${AZURE_CLIENT_ID}" \
      --data-urlencode "grant_type=client_credentials" \
      --data-urlencode "scope=https://storage.azure.com/.default" \
      --data-urlencode "client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer" \
      --data-urlencode "client_assertion@${AZURE_FEDERATED_TOKEN_FILE}" \
      --output /tmp/token.json \
      "${authority%/}/${AZURE_TENANT_ID}/oauth2/v2.0/token"
    token="$(sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p' /tmp/token.json)"
    rm -f /tmp/token.json
    [ -n "$token" ] || fail "no access_token in the token response."
    umask 077
    printf 'Authorization: Bearer %s\n' "$token" >/tmp/auth-header
    echo "Downloading ${MODEL_FILE} from Blob storage."
    curl --fail --silent --show-error --location --proto '=https' \
      --connect-timeout 30 --retry 3 --retry-delay 5 \
      --header @/tmp/auth-header \
      --header "x-ms-version: 2022-11-02" \
      --output "$partial" "$BLOB_URL"
    rm -f /tmp/auth-header
    ;;
  *)
    fail "unknown SOURCE_TYPE '${SOURCE_TYPE}' (use huggingface or blob)."
    ;;
esac

if ! verify "$partial"; then
  rm -f "$partial"
  fail "sha256 mismatch for ${MODEL_FILE}. The file was deleted. Check MODEL_SHA256 and the source."
fi

mv "$partial" "$dest"
echo "OK: ${MODEL_FILE} downloaded and verified."
ls -l "$dest"
