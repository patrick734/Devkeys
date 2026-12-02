# Devkeys ($KEYS)

Key markets for the team behind any coin launched on Montra on **Elysium mainnet** (chain 99901). Only the wallet a coin
names as its creator can open that coin's market, so every market is the real team's. Keys trade on a fixed bonding
curve. Every trade pays the team and the key holders, and the team can share more with holders (for example what its
coin earns on Swapline, Limits or Drip), streamed over three days.

| Folder | What's in it |
|---|---|
| `contracts/` | Foundry: `Devkeys` (built on Rooms' `RoomKeys`), `KeysFeeVault`, 25 tests incl. a solvency fuzz test, a fork test on $ROOM, deploy and verify scripts |
| `web/` | Next.js site: find a coin's keys, open your market (creators), buy and sell keys, holder rewards and claims, share with holders, creator fee claims, docs |
| `brand/` | Token image, X profile picture and banner |

## The contract

- **Markets.** `open(coin)` can only be called by the wallet `coin.creator()` returns. It buys key 1 for the creator,
  and that key stays locked.
- **Curve.** The next key at supply s costs `P0 + 0.075·P0·s + 0.001·P0·min(s, 40)²`. `P0` is set at deploy (0.01
  HYPE by default). Selling pays the price of the last key, so the contract can always buy every key back.
- **Fees on every buy and sell:** creator 4%, holders 2%, protocol 2%.
  - Together they're capped at 10% in bytecode, and changes wait 2 days.
  - A sell within 24h of the seller's last buy adds a flip fee (4% falling to 0 over the day), which goes to holders.
- **Holder rewards.** These are the holders' share, flip fees, and anything anyone adds with `addRewards(coin)`.
  - They stream over 3 days to whoever holds keys, pro rata, so buying just before a payout only earns what streams
    while you hold.
  - Holders take theirs with `claimRewards(coin)`.
- **Guards:**
  - only the creator can buy for the first 3 minutes;
  - at most 5 keys, and never more than 10% of supply, per buy;
  - a 30-minute sell cooldown after a wallet's last buy;
  - keys can't be transferred.
- **Payouts.** Creator and protocol fees are credited to `owed`. `withdraw(account)` can be called by anyone and always
  pays that account; the protocol's share goes to the fee vault.
- **Reading.** `getMarket`, `getMarkets(coins)`, `coinsCount`, `coinsPage(start, limit)`, `heldBy(holder)`, `balanceOf`,
  `pendingRewards`, `priceAt`, `getBuyPriceAfterFee`, `getSellPriceAfterFee`, `streamRate`; events `MarketOpened`,
  `KeysBought`, `KeysSold` and `RewardsAdded`.
- **Owner:** can propose fees (timelocked and capped) and change the protocol recipient, nothing else.

## Tests

```bash
cd contracts && npm install && forge test        # 25 tests incl. fuzz: the curve's closed form, and solvency after random trading
ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract DevkeysFork -vv   # real $ROOM and its real creator
cd ../web && npm install && npm run typecheck && npm run build
```

On the fork:
- a stranger couldn't open $ROOM's market, and the wallet $ROOM names as creator could;
- key 2 cost 0.0116 HYPE with fees;
- after the creator shared 1 HYPE, a fan holding half the keys had 0.5002 HYPE three days later.

The site was also tested end to end on a fork with $ROOM, using a browser wallet for a fan and for $ROOM's real
creator:
- the fan was told only the creator can open the market;
- the creator opened it for 0.0108 HYPE;
- the fan's buy was blocked during the 3-minute creator window, then went through;
- the creator shared 1 HYPE;
- a day later the fan claimed 0.1667 HYPE (half of the third that had streamed) and sold their key;
- the creator claimed its 4% and couldn't sell its locked key;
- the market list and My keys showed the right figures;
- no page errors, and no horizontal overflow on a phone.

## Launch runbook

1. **Deploy** from a fresh wallet: `forge script script/Deploy.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --account <keystore>`.
   Optional env: `OWNER`, `TREASURY`, `KEY_START_PRICE` (wei; 0.01 HYPE by default).
2. **Verify**: `OWNER=0x… ./script/verify.sh <vault> <devkeys>` (with the same `KEY_START_PRICE` if you changed it).
3. **Fill in `web/src/config/site.ts`** (`devkeys`, `feeVault`, `deployBlock`) and put the site on Vercel (root `web`).
4. **Before launching $KEYS**: `python3 tools/launch-check.py bots` from the Flip repo; afterwards its `report` command.
5. **After $KEYS launches**: set `addresses.token`, then open $KEYS's own key market from its page with the launching
   wallet.
