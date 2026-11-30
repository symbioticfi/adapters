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
queries need no protocol prefix: every source exposes `liquidity`, and Aave V3 adds
`liquidityWithBorrow` for collateral supporting debt.

For a withdrawal funding source the builder sets `capacity.target` to the relevant instance
and constructs `capacity.data` from the accepted strategy's pool, token and custody account.
These contracts grant no permissions and hold no assets. The selected Merkle leaf
and its executor role remain the authorization boundary.

| Query                                                       | Capacity and supported state                                                                              |
| ----------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `AaveV3Liquidity.liquidity(pool, asset, account)`           | Minimum of aToken balance and virtual underlying liquidity, matching `AaveV3Adapter`.                     |
| `AaveV3Liquidity.liquidityWithBorrow(pool, asset, account)` | aToken balance, underlying/virtual cash and collateral headroom at the protocol's `1e18` health boundary. |
| `AaveV4Liquidity.liquidity(spoke, reserveId, account)`      | Minimum of account supplied assets, Hub liquidity and Spoke added assets; no debt calculations.           |
| `EulerLiquidity.liquidity(vault, account)`                  | The Euler vault's native `maxWithdraw(account)` in underlying asset units.                                |
| `MorphoLiquidity.liquidity(vault, account)`                 | Fee-adjusted share value, exit gates and idle assets plus the single configured liquidity-adapter exit.   |

`MorphoLiquidity.liquidity(morpho, marketParams, account)` covers a direct Blue loan-supply position. It uses the same calculation as Morpho's `VaultV2LiquidityLib.morphoMarketAdapterLiquidity`: accrued market balances and fee dilution, downward-rounded supply shares, market supply minus borrowing, and the actual loan-token balance held by Morpho. The explicit account replaces the vault adapter as the source of supply shares. Both entry points share this arithmetic. The recipe consumes one scalar read; the helper reads the market once. The existing vault overload is unchanged.

Every successful response is one ABI-encoded `uint256` in the funding token's
base units. Account arguments are explicit: the query caller is the RecipeExecutor,
not the adapter. Direct Morpho Vault V1 funding sources are unsupported.

For ordered funding, the Aave, Euler and Morpho Vault V2 queries accept a final `uint256 needed` argument:

```solidity
aaveV3.liquidity(pool, asset, account, needed);
aaveV3.liquidityWithBorrow(pool, asset, account, needed);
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

`AaveV3Liquidity.liquidity` only sizes liquidity. It does not inspect debt, health, reserve flags,
account modes or prices. Aave's withdrawal itself still enforces protocol checks.
Use `liquidityWithBorrow` when the account has borrowing; the LL, 3F and health-recovery
examples use this debt-aware query. Both share the same deployment, because they share
their reserve and user-configuration reads.

`AaveV4Liquidity.liquidity` uses the Spoke's reserve identifier to resolve its
Hub and Hub asset identifier. Native getters apply share conversion and rounding;
the liquidity cap uses Hub accounting rather than its raw ERC-20 balance. This query
does not check borrowing, collateral health, reserve pause or Spoke status. Use it
for positions without borrowing; the protocol checks execution. There is no V4
debt-aware withdrawal query.

Borrow amounts are selected and simulated off-chain. These sources expose no borrowing
capacity calculation or curator-specific health-floor calculation. The approved
`RecipeCapability` leaf continues to enforce the configured health floor
against the actual resulting position. Even the debt-aware Aave estimate may exceed what
a stricter leaf permits; an off-chain planner must choose the smaller amount and
use a recipe that accepts that amount, rather than the maximum-capacity funding
template below.

The debt-aware Aave query supports standard mode. eMode, isolation, siloed borrowing and
zero-LTV collateral combinations return zero until their separate rules are
implemented. Reserve-index padding protects scaled aToken rounding at the
health boundary. An additional one-basis-point collateral buffer covers the
post-withdraw aggregate-threshold truncation in Aave V3.3/V3.4; it remains
conservative on later versions. Morpho V2 supports the standard market adapter and ERC-4626
wrapper adapter; unknown adapter families contribute zero, and nested V2 wrappers
are limited to four levels. The V2 helper never substitutes all adapter assets
for liquidity in its single exit market. Failed reads revert.

See [source provenance and integration changes](UPSTREAM.md).
Vault V2 uses Morpho's snippets library and native periphery arithmetic. The basic Aave query
copies `AaveV3Adapter` liquidity sizing; the debt-aware query uses native account data and
copied percentage math, with local withdrawal constraints.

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

The fork tests pin Ethereum block 25,892,000 and exercise Aave V3 and V4 withdrawals without debt,
collateral withdrawals with outstanding debt and a Morpho V2 deposit/withdrawal through
MerkleAccount. The mixed-collateral Aave test also runs at block 22,000,000 with
`MAINNET_FORK_BLOCK=22000000 --match-test test_MainnetAaveV3MixedCollateral` to
check the older aggregate-threshold rounding. Unit/fuzz tests cover
withdrawal solvency, native-unit rounding, pool cash, unsupported Aave V3 states,
Aave V4 account/Hub/Spoke liquidity bounds, Euler native withdrawal caps,
Morpho V2's configured exit market, accrued interest, exit gates and failed reads.
Borrow health-factor tests remain separate and do not depend on these liquidity sources.

## Mainnet deployment

The shared Vault V2 / Blue helper is `0xA8033BfAf6315D05d119a339bA94B0402E93e886` (transaction `0x5e537c447b19a498ef0069621932a3d07dffad835efe5c38a5129342616afd2f`). It replaces the Vault V2-only helper `0xdF417AeC7db5d2A1A2AdCFcc73E058aC1835608f` for newly compiled recipes. Existing saved recipes keep their original reads until their owners update them.

Deploy with `script/deploy/merkle/DeployMorphoLiquidity.s.sol:DeployMorphoLiquidity`; the contract is stateless and has no owner or initialization arguments.
