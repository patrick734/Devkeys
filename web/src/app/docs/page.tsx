import type { Metadata } from "next";
import { Bullets, DocLayout, type DocSection } from "@/components/doc-layout";
import { ELYSIUM, SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";

export const metadata: Metadata = { title: `Docs · ${SITE.brand.name}` };

function A({ address }: { address?: string }) {
  if (!address) return <span className="num text-[12px] text-dim">at launch</span>;
  return (
    <a href={explorerAddress(address)} target="_blank" rel="noreferrer" className="num break-all text-[12px] text-sea hover:underline">
      {address} ↗
    </a>
  );
}

export default function Docs() {
  const t = SITE.brand.ticker;
  const sections: DocSection[] = [
    {
      id: "what",
      title: "What Devkeys does",
      body: (
        <p>
          Devkeys gives every coin launched on Montra on Elysium (chain {ELYSIUM.id}) a key market for the team behind it. Only the wallet the coin names as its creator can open
          it. Keys trade on a fixed price curve; their fees pay the team and the key holders, and the team can share more with holders whenever it likes.
        </p>
      ),
    },
    {
      id: "curve",
      title: "Prices",
      body: (
        <Bullets
          items={[
            <>Key 1 costs the start price (0.01 HYPE at launch); each next key costs 7.5% of that more, plus a small extra that grows up to key 40.</>,
            <>Selling a key pays the price of the last key bought, so the contract always holds enough to buy every key back.</>,
            <>Every buy and sell pays 8%: 4% to the team, 2% to key holders, 2% to Devkeys. Selling within 24 hours of a buy adds a flip fee of up to 4%, paid to holders.</>,
          ]}
        />
      ),
    },
    {
      id: "rewards",
      title: "Holder rewards",
      body: (
        <Bullets
          items={[
            <>
              Holders&apos; 2%, flip fees, and anything anyone adds (for example the team sharing what its coin earns on Swapline, Limits or Drip) go into the market&apos;s
              rewards.
            </>,
            <>Rewards stream over 3 days to whoever holds keys at each moment, pro rata. Buying just before a payout only earns what streams while you hold.</>,
            <>Claim whenever you like from the coin&apos;s page or My keys.</>,
          ]}
        />
      ),
    },
    {
      id: "teams",
      title: "For teams",
      body: (
        <Bullets
          items={[
            <>Open your coin&apos;s page while connected with the wallet that launched it, and press Open. You buy key 1, which stays locked.</>,
            <>For the first 3 minutes only you can buy; after that, anyone. Your 4% of every trade is claimable at any time, by you or anyone on your behalf.</>,
            <>Share with holders from the coin&apos;s page. Don&apos;t promise holders returns: keys are not an investment product.</>,
          ]}
        />
      ),
    },
    {
      id: "token",
      title: `Fees and $${t}`,
      body: (
        <p>
          Devkeys&apos; 2% goes to the fee vault, which sends it only to the treasury. Fees can never total more than 10% and any change waits 2 days. ${t} is Devkeys&apos; token
          on Montra.
        </p>
      ),
    },
    {
      id: "contracts",
      title: "Contracts & addresses",
      body: (
        <div className="space-y-2">
          {[
            ["Devkeys", SITE.addresses.devkeys],
            ["Fee vault", SITE.addresses.feeVault],
            [`$${t} token`, SITE.addresses.token],
          ].map(([k, v]) => (
            <div key={k} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 border-b border-line pb-2">
              <span className="text-text">{k}</span>
              <A address={v || undefined} />
            </div>
          ))}
        </div>
      ),
    },
    {
      id: "devs",
      title: "For developers",
      body: (
        <p>
          <span className="num">open(coin)</span> (creator only), <span className="num">buy(coin, amount)</span> with <span className="num">getBuyPriceAfterFee</span> as value,{" "}
          <span className="num">sell(coin, amount, minProceeds)</span>, <span className="num">addRewards(coin)</span>, <span className="num">claimRewards(coin)</span>,{" "}
          <span className="num">withdraw(account)</span>. Reads: <span className="num">getMarket</span>, <span className="num">getMarkets</span>,{" "}
          <span className="num">coinsPage</span>, <span className="num">heldBy</span>, <span className="num">balanceOf</span>, <span className="num">pendingRewards</span>,{" "}
          <span className="num">priceAt</span>. Events: <span className="num">MarketOpened</span>, <span className="num">KeysBought</span>, <span className="num">KeysSold</span>,{" "}
          <span className="num">RewardsAdded</span>.
        </p>
      ),
    },
  ];
  return (
    <DocLayout
      label="Docs"
      title={`How ${SITE.brand.name} works`}
      summary={<p>Key markets for the team behind any Montra coin. Holders share the fees and whatever the team shares with them.</p>}
      sections={sections}
    />
  );
}
