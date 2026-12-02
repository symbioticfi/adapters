#!/bin/sh
set -eu

: "${CCTP_TESTNET_KEYSTORE_JSON:?missing testnet deployer keystore}"
: "${CCTP_TESTNET_KEYSTORE_PASSWORD:?missing testnet deployer keystore password}"

umask 077
secret_dir="$(mktemp -d /tmp/testnet-cctp.XXXXXX)"
printf '%s' "$CCTP_TESTNET_KEYSTORE_JSON" > "$secret_dir/keystore.json"
printf '%s' "$CCTP_TESTNET_KEYSTORE_PASSWORD" > "$secret_dir/password"
unset CCTP_TESTNET_KEYSTORE_JSON CCTP_TESTNET_KEYSTORE_PASSWORD

exec python3 /app/cctp_attester.py --config /app/cctp-deployments.json \
    --keystore "$secret_dir/keystore.json" --password-file "$secret_dir/password" \
    --state /tmp/cctp-relay-state.json --bind 0.0.0.0 --relay
