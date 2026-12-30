#!/usr/bin/env bash
# Prints the pallet-revive genesis accounts Aglais needs before any Quip deploy:
# CreateX, EntryPoint v0.7, and the SenderCreator that EntryPoint created in its
# constructor (its address is baked into the EntryPoint bytecode).
# Code is copied from Ethereum. Read-only.
# Usage: script/gen-aglais-predeploys.sh <ethereum-rpc-url> > aglais-predeploys.json
set -euo pipefail
RPC=${1:?usage: script/gen-aglais-predeploys.sh <ethereum-rpc-url>}
[ "$(cast chain-id --rpc-url "$RPC")" = 1 ] || { echo "not Ethereum mainnet" >&2; exit 1; }

row() { # address, nonce, storage
  local code; code=$(cast code "$1" --rpc-url "$RPC")
  [ "$code" != 0x ] || { echo "no code at $1" >&2; exit 1; }
  printf '%s' "$code" | jq -R --arg a "$1" --argjson n "$2" --argjson s "$3" '{address: $a, nonce: $n, code: ., storage: $s}'
}
{
  row 0xba5ed099633d3b313e4d5f7bdc1305d3c28ba5ed 1 '{}'
  row 0x0000000071727de22e5e9d8baf0edac6f37da032 2 '{"0x0000000000000000000000000000000000000000000000000000000000000002": "0x0000000000000000000000000000000000000000000000000000000000000001"}' # reentrancy guard: not entered
  row 0xefc2c1444ebcc4db75e7613d20c6a62ff67a167c 1 '{}'
} | jq -s '{revive: {accounts: .}}'
