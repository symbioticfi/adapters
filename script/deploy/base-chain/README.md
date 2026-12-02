# 3F on Base

The Ethereum MerkleAccount uses the Base OptimismPortal to dispatch allowed actions to its alias-controlled
AccessManager on Base. See the [operations runbook](ALIAS_RUNBOOK.md).

The [3F deployment addresses](three-f-deployments.json) cover [Base](https://docs.3f.xyz/protocol/deployments/?chain=base)
and [Base Sepolia](https://docs.3f.xyz/protocol/deployments/?chain=base-sepolia). Base Sepolia's 3F deployment settles
in mock USDC. The scripts use the Ethereum–Base mainnet CCTP route with native USDC.
