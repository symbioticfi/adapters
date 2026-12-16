# Recipe post-swap redemption matrix

At Ethereum block **26,005,394**, the [mainnet fork suite](../test/adapters/merkle-adapter/RecipeRedemptionsMainnet.t.sol)
defines **62 tests across 56 tokens**. These cover 55 purchase and redemption paths,
three existing rejection cases (bEQTY enrollment, fresh sUSD3 cooldown and SPKCC/USDC)
and four additional InfiniFi cases for combined minting and locking, restricted
transfers, pending losses and queued payouts.

Each successful path runs the production RecipeExecutor, MerkleAdapter and
LiquidLaneConnector with actual Merkle proofs and leaf roles. After the swap,
the post-action batch consumes exactly the incoming RWA amount while preserving
the account's prior RWA balance. This checks consumption of the swapped token.
Most asynchronous paths stop at a request, receipt or escrow transfer.
The InfiniFi cases continue through withdrawal and USDC settlement.

## Calls and observed results

`a` is the swapped RWA amount. Call targets are the named token, vault, gateway
or issuer endpoint; beneficiary, owner and controller arguments are the account
unless shown otherwise. Approvals and every subsequent call require their own
approved leaf, a proof under the accepted root and a role granted to RecipeExecutor.
The curator commits the ordered redemption leaves as part of the recipe. Runtime calls
must match that exact sequence; the solver supplies amounts and proofs.

| Tokens                                                                                                                                                                                                                                                   | Post-action sequence                                                                           | Result asserted on the fork                                                                                             | Prerequisites exercised                                                                                                                                                                                         |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Centrifuge (7):** ACRDX, HYB, JAAA, JTRSY, deCRDX, deJAAA, deJTRSY                                                                                                                                                                                     | USDC vault `requestRedeem(a, account, account)`                                                | Pending redeem request equals `a`.                                                                                      | Issuer membership for both connector and account, granted through the token's hook by an authorized member administrator.                                                                                       |
| **Midas (24):** CarryTradeUSDTRYLeverage, StockMarketTRBasisTrade, mAPOLLO, mBASIS, mBTC, mEDGE, mEVUSD, mFARM, mF-ONE, mGLO, mGLOBAL, mHYPER, mHyperBTC, mHyperETH, mM1-USD, mMEV, mROX, mRe7BTC, mRe7YIELD, mSL, mTBILL, mevBTC, msyrupUSD, msyrupUSDp | Token `approve(redemptionVault, a)` → vault `redeemRequest(outputToken, a)`                    | Stored pending request names the account and chosen output token, with a positive requested amount no greater than `a`. | Vault minimum, enabled output route, applicable greenlist, unpaused vault/function and healthy feed. Fork governance and timestamp changes are detailed below.                                                  |
| **Figure (2):** PRIME, AUTO                                                                                                                                                                                                                              | Token `redeem(a, account, account)` → underlying yield vault `requestRedeem(previewRedeem(a))` | Pending underlying-vault redemption records the expected shares and positive assets.                                    | Redeemable wrapper capacity and an available underlying request path; no issuer enrollment changes in this test.                                                                                                |
| **GAIB:** sAID                                                                                                                                                                                                                                           | `unstake(a)`                                                                                   | Positive pending unstake amount.                                                                                        | Issuer's current unstake conditions; no enrollment changes in this test.                                                                                                                                        |
| **Theo:** sthUSD                                                                                                                                                                                                                                         | `initiateRedeem(a, account)`                                                                   | Request contains exactly `a` shares, positive assets and a future claimable timestamp.                                  | Issuer delay applies; the test stops before claiming.                                                                                                                                                           |
| **Noon:** sUSN                                                                                                                                                                                                                                           | `redeem(a, withdrawalHandler, account)`                                                        | Positive, unclaimed withdrawal request belonging to the account.                                                        | The receiver must be the issuer's withdrawal handler for this path.                                                                                                                                             |
| **3Jane:** USD3                                                                                                                                                                                                                                          | `redeem(a, account, account)`                                                                  | Native USDC proceeds reach the account.                                                                                 | Live issuer redemption capacity; amount uses the token's six decimals.                                                                                                                                          |
| **3Jane:** sUSD3                                                                                                                                                                                                                                         | `redeem(a, account, account)`                                                                  | USD3 proceeds reach the account; cooled shares decrease by exactly `a`.                                                 | Preexisting, matured cooldown capacity within its withdrawal window, with `a = maxRedeem(account)`. See the cooldown explanation below.                                                                         |
| **InfiniFi (7)** iUSD and liUSD for 1, 2, 4, 6, 8 and 13 weeks                                                                                                                                                                                           | Approve gateway, then `redeem(account, a, minAssetsOut)` or `startUnwinding(a, epochs)`        | Immediate USDC, or withdrawal into iUSD followed by redemption. Separate FIFO test covers two claims.                   | Unrestricted sender, correct bucket, matured position and no unapplied losses.                                                                                                                                  |
| **Lido:** wstETH                                                                                                                                                                                                                                         | `approve(queue, a)` → queue `requestWithdrawalsWstETH([a], account)`                           | One account-owned withdrawal request with positive stETH amount, not claimed.                                           | Queue request bounds and available request path.                                                                                                                                                                |
| **Ether.fi:** weETH                                                                                                                                                                                                                                      | `unwrap(a)` → eETH `approve(pool, output)` → pool `requestWithdraw(account, output)`           | Account receives one withdrawal NFT.                                                                                    | `output = getEETHByWeETH(a)`; account must implement the ERC-721 receiver callback.                                                                                                                             |
| **OpenEden:** HYBOND                                                                                                                                                                                                                                     | `approve(express, a)` → express `requestRedeem(account, a)`                                    | Pending redeem amount equals `a`.                                                                                       | Authorized KYC operator enrolls both connector and account; `a` meets `redeemMinimum()`.                                                                                                                        |
| **Pareto:** AA_FalconXUSDC                                                                                                                                                                                                                               | `approve(queue, a)` → queue `requestWithdraw(0.4a)` → queue `requestWithdraw(0.6a)`            | Next-epoch withdrawal shares total `a`; approval is fully consumed.                                                     | Queue/epoch eligibility and Keyring access. The fork owner disables Keyring enforcement through the real governance setter.                                                                                     |
| **Securitize (2):** ACRED, STAC                                                                                                                                                                                                                          | Token `transfer(redemptionWallet, a)`                                                          | Redemption wallet receives exactly `a`.                                                                                 | Issuer investor/wallet enrollment and matured transfer restrictions. This proves receipt by the redemption wallet, not an onchain claim or payout.                                                              |
| **Securitize:** VBILL                                                                                                                                                                                                                                    | `approve(offRamp, a)` → off-ramp `redeem(a, expected)`                                         | Account receives exactly `expected` RLUSD.                                                                              | Qualified-investor enrollment, matured transfer restrictions and off-ramp liquidity; `expected = calculateLiquidityTokenAmount(a)`.                                                                             |
| **Makina:** DUSD                                                                                                                                                                                                                                         | `approve(redeemer, a)` → redeemer `requestRedeem(a, account, 0)`                               | Account receives a redemption receipt NFT.                                                                              | Account must implement the ERC-721 receiver callback. No issuer authorization changes are made in this test.                                                                                                    |
| **Superstate:** USCC                                                                                                                                                                                                                                     | `offchainRedeem(a)`                                                                            | Total supply falls by exactly `a`.                                                                                      | Allowlist owner grants the connector and account the `USCC` protocol-address permission. Offchain payout routing and payment are not verified.                                                                  |
| **Spiko:** SPKCC                                                                                                                                                                                                                                         | `transferAndCall(redemption, a, abi.encode(USDC, salt))`                                       | Pending request with a future deadline; redemption contract escrows exactly `a`.                                        | Existing holder group 6 for connector and account, issuer-enabled SPKCC/USDC route and request minimum. Both enrollment and route enablement are fork governance setup.                                         |
| **DigiFT:** bEQTY — blocked                                                                                                                                                                                                                              | Intended: `approve(manager, a)` → manager `redeem(token, USDC, a, timestamp)`                  | Actual connector-to-account transfer reverts `Forbid transfer`; the whole swap rolls back.                              | `addWhiteContract` requires issuer multisignatures. No signatures are fabricated and no transfer restriction is bypassed. The intended redemption call is never reached, so its compatibility remains unproven. |

The Midas helper starts from each test's preferred output and selects the first
registered payment token if that preference is absent. The stored request is
checked against the actual selection. mBASIS has no registered output at this
block, so its test explicitly adds USDC before requesting redemption. No Midas
test demonstrates delivery of the requested output asset.

## InfiniFi settlement

The [gateway](https://etherscan.io/address/0x3f04b65Ddbd87f9CE0A2e7Eb24d80e7fb87625b5#readProxyContract)
pulls approved tokens from the caller. The account receives its own mints and payouts.
Each stage runs through RecipeExecutor with approved leaves and fresh proofs.

1. Mint with `mint(account, usdcAmount)`. Optionally approve iUSD and call
   `createPosition(iusdAmount, epochs, account)`. The combined `mintAndLock` returns
   the iUSD amount deposited, so measure newly issued liUSD by its balance change.
2. For locked shares, approve only the purchased amount and call `startUnwinding(shares, epochs)`.
   Check `transferRestrictions(sender) <= block.timestamp` for each transfer, including the
   account's transfer into the gateway. An active restriction rolls back the swap and unwind.
3. Persist the account and the transaction's block timestamp. The [unwinding module](https://etherscan.io/address/0x7092A43aE5407666C78dBEA657a1891f42b3dFcc#code)
   permits only one start per account per second across all buckets. Each duration begins at the next
   weekly epoch (Sunday 00:00 UTC). Read `balanceOf(account, start)` for current iUSD value.
   On maturity call `withdraw(start)` and measure actual iUSD received.
4. For iUSD, call `redeem(account, amount, minAssetsOut)` after approval. The minimum applies
   only to the instant USDC payment. Allow zero only when queueing is acceptable. An empty queue
   can pay in full or in part. A nonempty queue defers the entire payment. During unapplied
   losses the connector can still quote a price, but the gateway blocks withdrawal and redemption.
5. The [redeem controller](https://etherscan.io/address/0xCb1747E89a43DEdcF4A2b831a0D94859EFeC7601#code)
   funds queued iUSD in FIFO order. `userPendingClaims(account)` is funded USDC.
   Use `claimRedemption()` from the same account to collect it. The queue can still contain
   unfunded iUSD after a claim. Reconcile the account's cash delta separately from outstanding requests.

## Fork setup and limits

The fork uses deployed mainnet token and issuer contracts. **Issuer calls and
their return values are not mocked.** The test deploys the account and connector
through their production factories, but uses local vault, delegator, registry
and NAV-oracle fixtures. InfiniFi uses [the seven connector oracles](LIQUID-LANE-ORACLES.md#infinifi)
and mints the purchased inventory from seeded USDC. Other cases use a fixed `1e18`
price and seeded inventory. Each normal success retains seven preexisting RWA
base units and pays the quoted USDC to the swap recipient. Packed Centrifuge
balances use `vm.store`. The fixture establishes call and balance compatibility
under the tested conditions.

Issuer setup is explicit and runs only on the fork:

- **InfiniFi** uses the real gateway, tokens, controllers and loss checks. Advancing fork time to
  maturity leaves a farm's external USDC/USD report stale. The tests mock only that Chainlink
  round's timestamps, retaining the captured price. They do not simulate future yield distributions.
  The queue test impersonates a pause-role holder to pause the liquidity hook, then a farm manager
  to fund two tickets in two installments with seeded USDC. The rejection tests impersonate the
  allocation voter to restrict the account, or increase iUSD supply without backing on the fork.
- **Midas:** real administrators grant applicable greenlist and pause roles,
  unpause the vault or `redeemRequest` where necessary, and rewind the timestamp
  into the existing feed's healthy interval when its read is stale. Historical
  feed data is unchanged. mBASIS additionally grants the vault role and calls
  `addPaymentToken(USDC, mTokenDataFeed, 0, type(uint256).max, true)`. That is test
  output configuration, not an assertion that live mBASIS supports USDC today.
- **Pareto:** the CDO owner calls `setKeyringParams(address(0), 0)`. The test uses
  real queue and epoch state, but does not demonstrate acquiring a production
  Keyring credential.
- **Securitize:** the registry administrator registers a US investor, sets the
  required attributes, adds both contract wallets and adds the qualified
  attribute for VBILL. It issues tokens at a timestamp earlier than the US lock
  period, then restores fork time. This creates genuinely matured issuer state
  on the fork; it does not establish that fresh live holdings can transfer.
- **Superstate:** the real allowlist owner grants the `USCC` protocol-address
  permission to both contracts. The successful burn leaves offchain onboarding
  and payout untested.
- **Spiko:** the active authority administrator adds both contracts to existing
  holder group 6 and calls `registerOutput(SPKCC, USDC, true)`. A separate test
  retains the live output configuration and proves atomic rejection with
  `Input/Output pair is not authorized`, leaving no pending request.
- **NFT receivers:** weETH and DUSD install an ERC-721 holder capability on the
  account through its capability registry. The issuer's safe-mint callback is
  executed normally.

The successful sUSD3 test starts a real cooldown on existing account inventory,
advances to `cooldownEnd + 1`, checks the withdrawal window and reads the actual
`maxRedeem(account)`. The issuer's asset/share rounding can make this cap smaller
than the original cooled share amount. The connector then supplies exactly that
cap and the batch redeems it. Incoming tokens do not reset the recipient's
cooldown: the account finishes with its original RWA balance, while its cooled
allowance falls by the exact redeemed amount. This path consumes **preexisting
matured account capacity**; it does not make newly received shares immediately
redeemable without that capacity. Repeated executions must recheck the remaining
cap and window. A separate test uses only `startCooldown(a)` after the swap:
because this retains the RWA balance, RecipeExecutor rejects it and rolls back both the
swap and the cooldown.

## Reproduce

Run from the repository root with an Ethereum archive RPC endpoint supplied
privately in `ETH_RPC_URL`:

```sh
: "${ETH_RPC_URL:?Set ETH_RPC_URL in the environment}"
MAINNET_FORK_BLOCK=26005394 forge test \
  --match-path test/adapters/merkle-adapter/RecipeRedemptionsMainnet.t.sol -vv
```

The suite defaults to that same block. Without `ETH_RPC_URL`, it skips; a skipped
run is not issuer verification. Changing the block requires rechecking issuer
permissions, configured output routes, feed freshness, liquidity and cooldown
capacity. The RecipeExecutor port compiles in the full suite; its archive-RPC
checks must be run with the fork prerequisites above before claiming live issuer verification.

## Delayed payouts and repeatable requests

A request, receipt or escrow balance is not a final payout. Configure later phases
for the specific issuer and repayment asset:

- Midas request redemptions push the configured payment token when the issuer
  approves them; do not configure a user claim call for that payout.
- Spiko, Superstate and Securitize ACRED/STAC can settle offchain. Wait for actual
  repayment-token delivery to the MerkleAccount before an onchain repayment.
  Securitize VBILL's synchronous redemption is a separate mechanism.
- Use the standalone `claim` template for verified onchain claim methods, then
  `health-repay` after cash arrives. Example normalized queries are not issuer APIs.
- For cash received in an earlier transaction, use `health-repay` with a
  bounded `maxRepayment` and no reserved cash. Run this phase before another
  recovery/request run so already-paid principal does not cause extra requests.

Receipt limits must apply to `after - before`, not the account's total receipts.
Rebuild existing LL recipes and apply the curator's new `setRecipe` calldata to
replace the old absolute-balance check.

For Spiko, use [SpikoRedemption.action](../script/recipes/SpikoRedemption.sol) to
allow a runtime salt while pinning the token, redemption contract, amount, output
asset and ABI layout. For `transferAndCall(address,uint256,bytes)` containing
`abi.encode(outputAsset, salt)`, only salt bytes 164–195 are masked. Generate a
fresh salt for each request, for example from an account-specific monotonic
client nonce; a reused amount/salt pair produces the same rejected request ID.
Rebuild the leaf, root and recipe when replacing an existing salt-pinned leaf.

The mGLO fork case uses the mainnet mGLO token and standard USDC request vault through the existing Merkle recipe. The helper may grant issuer roles on the local fork, as described above; this proves execution compatibility, not production greenlisting or issuer settlement. Instant redemptions and deferred holdback accounting are excluded.
