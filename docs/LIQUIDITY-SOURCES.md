# Withdrawal liquidity sources

Each protocol's queries live in their own stateless contract, deployed independently:

```solidity
new ImmutableFactory(type(AaveV3Liquidity).creationCode);
new ImmutableFactory(type(AaveV4Liquidity).creationCode);
new ImmutableFactory(type(MorphoLiquidity).creationCode);
new ImmutableFactory(type(EulerLiquidity).creationCode);
// Then factory.create("") creates and registers an instance.
```

Deploy only the sources a strategy uses. Because each contract covers one protocol, its
every source exposes `liquidity`. The Aave queries assume the source account has no debt on the pool or Spoke.

For a withdrawal funding source the builder sets `capacity.target` to the relevant instance
and constructs `capacity.data` from the accepted strategy's pool, token and custody account.
These contracts grant no permissions and hold no assets. The selected Merkle leaf
and its executor role remain the authorization boundary.

| Query                                                  | Capacity and supported state                                                                            |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------- |
| `AaveV3Liquidity.liquidity(pool, asset, account)`      | Minimum of aToken balance and virtual underlying liquidity, matching `AaveV3Adapter`.                   |
| `AaveV4Liquidity.liquidity(spoke, reserveId, account)` | Minimum of account supplied assets, Hub liquidity and Spoke added assets; no debt calculations.         |
| `EulerLiquidity.liquidity(vault, account)`             | The Euler vault's native `maxWithdraw(account)` in underlying asset units.                              |
| `MorphoLiquidity.liquidity(vault, account)`            | Fee-adjusted share value, exit gates and idle assets plus the single configured liquidity-adapter exit. |

`MorphoLiquidity.liquidity(morpho, marketParams, account)` covers a direct Blue loan-supply position. It uses the same calculation as Morpho's `VaultV2LiquidityLib.morphoMarketAdapterLiquidity`: accrued market balances and fee dilution, downward-rounded supply shares, market supply minus borrowing, and the actual loan-token balance held by Morpho. The explicit account replaces the vault adapter as the source of supply shares. Both entry points share this arithmetic. The recipe consumes one scalar read; the helper reads the market once. The existing vault overload is unchanged.

Every successful response is one ABI-encoded `uint256` in the funding token's
base units. Account arguments are explicit: the query caller is the RecipeExecutor,
not the adapter. Direct Morpho Vault V1 funding sources are unsupported.

For ordered funding, the Aave, Euler and Morpho Vault V2 queries accept a final `uint256 needed` argument:

```solidity
aaveV3.liquidity(pool, asset, account, needed);
aaveV4.liquidity(spoke, reserveId, account, needed);
morpho.liquidity(vault, account, needed);
euler.liquidity(vault, account, needed);
```

These overloads return zero before any protocol read when `needed == 0`. Otherwise,
they return `min(needed, capacity)` using the same protocol calculations and checks
as the full-capacity queries above. Positive requests still propagate failed reads.

Bind `needed` to the recipe's calculated remaining shortfall, never to a caller
input. Process sources in the committed order, withdraw the returned amount, then
subtract it from the shortfall before querying the next source. The capped result
replaces the recipe's separate `min(capacity, remaining need)` calculation. Once
funded, later helpers return immediately and their venues are not queried.
Full-capacity queries remain available for position views.

Using the overloads requires deploying the updated helpers and rebuilding recipes
with their new selectors and shortfall bindings. Existing saved recipes keep their
original query behavior; the executor and account contracts need no changes.

Aave V3 and V4 size withdrawals from debt-free accounts. The capacity can overstate
the amount a borrower can withdraw. Aave checks solvency and reserve status during
withdrawal. Aave V4 uses the Spoke's reserve identifier to resolve the Hub and Hub
asset identifier. Native getters apply share conversion and rounding, and the cap
uses the Hub's accounted liquidity.

Borrow amounts and withdrawals from collateral supporting debt are sized off-chain.
Use an amount-sized recipe for those withdrawals. The approved `RecipeCapability`
leaf enforces its configured health floor against the resulting position.

Morpho V2 supports the standard market adapter and ERC-4626
wrapper adapter; unknown adapter families contribute zero, and nested V2 wrappers
are limited to four levels. The V2 helper never substitutes all adapter assets
for liquidity in its single exit market. Failed reads revert.

See [source provenance and integration changes](UPSTREAM.md).
Vault V2 uses Morpho's snippets library and native periphery arithmetic. The Aave V3 query
uses the same liquidity bound as `AaveV3Adapter`.

The existing LL/3F funding template consumes each source in order using
`min(capacity, remaining need)`. Its execution caller supplies runtime calls and proofs. The recipe binds the
calculated amount to the configured source argument offsets; this read-only helper
does not execute or rewrite calls. The recipe independently
checks every actual asset balance increase and the final spend, so stale state or
a rejected protocol action rolls the transaction back. Runtime-sized borrowing
recipes use inputs and approved guarded leaves instead of these capacity reads.

Validation:

```sh
FOUNDRY_DYNAMIC_TEST_LINKING=false forge test --match-contract '^LiquiditySourcesTest$'
# ETH_RPC_URL must be supplied privately in the environment.
FOUNDRY_DYNAMIC_TEST_LINKING=false forge test --match-contract LiquiditySourcesMainnetTest
```

The Ethereum fork tests exercise Aave V3 and V4 withdrawals without debt and a
Morpho V2 deposit and withdrawal through MerkleAccount. Unit and fuzz tests cover
Aave liquidity bounds, Euler native withdrawal caps, Morpho V2's configured exit
market, accrued interest, exit gates and failed reads.
Borrow health-factor tests remain separate and do not depend on these liquidity sources.

## Mainnet deployment

The shared Vault V2 / Blue helper is `0xA8033BfAf6315D05d119a339bA94B0402E93e886` (transaction `0x5e537c447b19a498ef0069621932a3d07dffad835efe5c38a5129342616afd2f`). It replaces the Vault V2-only helper `0xdF417AeC7db5d2A1A2AdCFcc73E058aC1835608f` for newly compiled recipes. Existing saved recipes keep their original reads until their owners update them.

Deploy with `script/deploy/merkle/DeployMorphoLiquidity.s.sol:DeployMorphoLiquidity`; the contract is stateless and has no owner or initialization arguments.
