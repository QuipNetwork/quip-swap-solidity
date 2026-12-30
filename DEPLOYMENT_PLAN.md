# Rollout plan: QuipSwap, ethereum-sdk and hashsigs

Goal: the same stack on every chain, with SHRINCS V5 as the only verifier for
accounts and for Omnibus. Addresses are identical on every chain.

| Contract | Address |
|---|---|
| SHRINCS V5 verifier | `0x650fE657d289F354352243100ae5d5c3cAe214B7` |
| SPHINCS+ delegate | `0xD0bADF4aF24f2CaF2AAf82a31c7296002CcD62e4` |
| WalletFactory | `0xA2B2F71456a799FCf4EF7A3111c4B96b3e928cc8` |
| Wallet implementation (pins V5) | `0xF1d46c0D63d4b9E818000A08B8814256Ff6A7683` |
| Omnibus | `0xA7955981D5759a799267063110Be0F7AeCc26F8A` |
| Retired: SHRINCS V4 | `0xF2f9E6D692da41b089c3c261c41509669eEc5567` |

Status on 2026-12-17:

- Steps 0-2 are done: Ethereum, BNB Chain and BNB testnet are live with V5.
- Step 3: V5 is active on Base, Base Sepolia and OP Sepolia. V4 is still active
  there too, until clients have switched.
- Step 4 waits on Sepolia ETH for the deployer. Step 5 waits on the chain team.

`make check-rollout RPC=...` gives the current state of a chain. It is read-only.
Steps 2-4 were rehearsed on local forks on 2026-12-17. Step 5 is untested.

## Step 0: Setup

`.env` needs working `API_URL_MAINNET`, `API_URL_BSC`, `API_URL_BSC_TESTNET`,
`API_URL_SEPOLIA`, `API_URL_BASE`, `API_URL_BASE_SEPOLIA`, `API_URL_OP_SEPOLIA`.

```bash
export OP=0xc68B64770Da7914DEb0EF238b048a0Bf3B5f6A26
export V5=0x650fE657d289F354352243100ae5d5c3cAe214B7
export V4=0xF2f9E6D692da41b089c3c261c41509669eEc5567
export SEP=https://ethereum-sepolia-rpc.publicnode.com
export AGL=https://evm-rpc.aglais.quip.network
```

## Step 1: Test against V5

hashsigs-solidity is pinned to v0.4.0 (V5) over HTTPS, so no SSH key is needed.

```bash
forge soldeer install
make check
```

## Step 2: BNB testnet, BNB Chain, Ethereum

Run the block once per chain, in this order, and stop on the first failure.

| Chain | `T` | `R` |
|---|---|---|
| BNB testnet | `bsc-testnet` | `API_URL_BSC_TESTNET` |
| BNB Chain | `bsc` | `API_URL_BSC` |
| Ethereum | `mainnet` | `API_URL_MAINNET` |

```bash
make deploy-$T-dry &&
make deploy-$T &&
make activate-verifier RPC=$R VERIFIER=$V5 &&
make check-rollout RPC=$R
```

If forge reports a missing receipt, run `check-rollout` before retrying.

### Commitment fee

Every deployment starts with a fee of 0; the constructor does not take one.
Testnets stay at 0. Mainnets charge the USD equivalent of the fee on Base
(7925700000000 wei of ETH), so the same amount on Ethereum and a converted
amount on BNB Chain. The fee is a fixed native amount: it does not follow prices.

```bash
cast call 0xA7955981D5759a799267063110Be0F7AeCc26F8A 'commitmentFee()(uint256)' --rpc-url $RPC
# owner action: setCommitmentFee(uint256), capped at 0.01 native
```

## Step 3: Move Base, Base Sepolia and OP Sepolia from V4 to V5

Once V4 is off, new commits signed for V4 are rejected. Base is in heavy use
(about 0.645 ETH of accrued fees on 2026-12-17): there, activate V5 alongside V4,
switch clients, and only then run the deactivate line.

```bash
for R in API_URL_BASE_SEPOLIA API_URL_OP_SEPOLIA; do   # Base: see above
  make activate-verifier   RPC=$R VERIFIER=$V5 &&
  make deactivate-verifier RPC=$R VERIFIER=$V4 &&
  make check-rollout       RPC=$R || break
done
```

## Step 4: Sepolia, full stack

Fund the deployer (or use a faucet):

```bash
cast send $OP --value 0.05ether --rpc-url $SEP --account <your-funded-keystore>
```

For each script, run it without `--broadcast --verify` first. A script's dry run
only passes once the one before it is live.

```bash
cd ../hashsigs-solidity; set -a; . ./.env; set +a
for s in DeploySPHINCSPlusC256sKeccak DeploySHRINCS256sKeccak; do
  FOUNDRY_PROFILE=production forge script script/$s.s.sol --rpc-url $SEP \
    --private-key $DEPLOYER_PK --sender $OP --broadcast --verify || break
done

cd ../quip-solidity; set -a; . ./.env; . ./.env.deploy; set +a
for s in 01_DeployFactory DeployShrincsWallet; do
  forge script script/$s.s.sol --rpc-url $SEP --sender $OP --broadcast --verify || break
done

cd ../quip-swap-solidity
make deploy-sepolia-dry
make deploy-sepolia
make activate-verifier RPC=API_URL_SEPOLIA VERIFIER=$V5
make check-rollout RPC=API_URL_SEPOLIA
```

Explorer verification of the factory and wallet implementations has failed
through the API on earlier chains. Use the explorer's web form with
`forge verify-contract --show-standard-json-input`.

## Step 5: Aglais (chain id 20033, pallet-revive)

**5a. Blocker, chain team.** CreateX and EntryPoint v0.7 are missing. CreateX's
pre-signed deployment allows at most 45M gas; Aglais needs about 880M. They must
be placed with root access or in a new genesis, together with EntryPoint's
helper, SenderCreator. Rehearse on a local Aglais node first.

```bash
script/gen-aglais-predeploys.sh https://ethereum-rpc.publicnode.com > aglais-predeploys.json
```

The output suits a new genesis. A live chain would need a runtime migration.

**5b. Fund.** Estimated 10+ AGLS; the faucet gives 10 per request.

```bash
curl -X POST https://faucet.aglais.quip.network/request \
  -H 'content-type: application/json' -d "{\"dest\":\"$OP\"}"
cast balance -e $OP --rpc-url $AGL
```

**5c. Config.** Add `20_033` to `testnetChains()` and port the chain identity
check from `../quip-token-aglais.patch`: every Aglais relaunch reuses the id.

**5d. Deploy.** Same scripts and order as Step 4, with `--rpc-url $AGL` and:

```bash
--broadcast --slow --skip-simulation --verify --verifier blockscout \
  --verifier-url https://explorer.aglais.quip.network/api/
```

Open point: the token patch found `--skip-simulation` necessary on Aglais, but
hashsigs-solidity's DEPLOYMENTS.md forbids it. Settle this in the rehearsal.

```bash
script/check-rollout.sh $AGL
```

## Step 6: Record it

```bash
for R in API_URL_MAINNET API_URL_BSC API_URL_SEPOLIA API_URL_BSC_TESTNET; do
  make sync-registry RPC=$R
done
make verify-omnibus
```

Then update `sdk/test/unit/deployments.test.ts` and the `DEPLOYMENTS.md` files in
hashsigs-solidity and quip-solidity, and bump and publish the SDK.

## Open questions

- Who controls root on Aglais, and is a relaunch planned? Step 5 waits on this.
