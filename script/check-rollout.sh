#!/usr/bin/env bash
# Read-only rollout check. Sends nothing and needs no key.
# Usage: script/check-rollout.sh <rpc-url>
# Exits 1 unless the whole stack is live and V5 is the verifier everywhere.
set -uo pipefail
RPC=${1:?usage: script/check-rollout.sh <rpc-url>}

CREATEX=0xba5Ed099633D3B313e4D5F7bdc1305d3c28ba5Ed
ENTRYPOINT=0x0000000071727De22E5E9d8BAf0edAc6f37da032
SPHINCS=0xD0bADF4aF24f2CaF2AAf82a31c7296002CcD62e4
SPHINCS_HASH=0xf85c8a48ba654fe1111a0a180f46d29918b640c7e0380898cbcc4c05560a8f70
V5=0x650fE657d289F354352243100ae5d5c3cAe214B7
V5_HASH=0x9c9dd934756e8a205417f75b0cda295d3da7b1a1c422dfeea598184cc9e2d48a
V4=0xF2f9E6D692da41b089c3c261c41509669eEc5567
FACTORY=0xA2B2F71456a799FCf4EF7A3111c4B96b3e928cc8
WALLET=0xF1d46c0D63d4b9E818000A08B8814256Ff6A7683
OMNIBUS=0xA7955981D5759a799267063110Be0F7AeCc26F8A
OPERATOR=0xc68B64770Da7914DEb0EF238b048a0Bf3B5f6A26

fail=0
lower() { tr '[:upper:]' '[:lower:]'; }
check() { # label, actual, expected
  if [ "$(printf %s "$2" | lower)" = "$(printf %s "$3" | lower)" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1: got '${2:-nothing}', want '$3'"; fail=1
  fi
}
call() { cast call "$@" --rpc-url "$RPC" 2>/dev/null; }
has_code() { local n; n=$(cast codesize "$1" --rpc-url "$RPC" 2>/dev/null); [ "${n:-0}" -gt 0 ] && echo yes || echo no; }

# Hash the code ourselves: `cast codehash` needs eth_getProof, which forks and
# some RPCs do not serve correctly.
code_hash() { cast keccak "$(cast code "$1" --rpc-url "$RPC" 2>/dev/null)" 2>/dev/null; }

echo "chain $(cast chain-id --rpc-url "$RPC"), operator balance $(cast balance -e $OPERATOR --rpc-url "$RPC")"
check "CreateX"                  "$(has_code $CREATEX)" yes
check "EntryPoint v0.7"          "$(has_code $ENTRYPOINT)" yes
check "SPHINCS+ delegate"        "$(code_hash $SPHINCS)" $SPHINCS_HASH
check "SHRINCS V5 verifier"      "$(code_hash $V5)" $V5_HASH
check "factory latest wallet"    "$(call $FACTORY 'latestWalletImpl()(address)')" $WALLET
check "wallet pins V5"           "$(call $WALLET 'SHRINCS_VERIFIER()(address)')" $V5
check "Omnibus factory"          "$(call $OMNIBUS 'WALLET_FACTORY()(address)')" $FACTORY
check "Omnibus owner"            "$(call $OMNIBUS 'owner()(address)')" $OPERATOR
check "Omnibus V5 active"        "$(call $OMNIBUS 'verifierActive(address)(bool)' $V5)" true
check "Omnibus V4 inactive"      "$(call $OMNIBUS 'verifierActive(address)(bool)' $V4)" false
exit $fail
