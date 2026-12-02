"use client";

import { SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";
import { Section } from "./ui";

/** What the contracts guarantee, and every address worth checking. */
export function Contracts() {
  const a = SITE.addresses;
  const rows: [string, string][] = [
    ["Devkeys", a.devkeys],
    ["Fee vault", a.feeVault],
    ["$" + SITE.brand.ticker + " token", a.token],
  ];
  const rules = [
    "Only the wallet a coin names as its creator can open that coin's key market, so every market is the real team's. Opening buys key 1, which stays locked.",
    "Keys are priced by a fixed curve: each costs a little more than the last, and selling pays the price of the last key. The contract always holds enough to buy every key back.",
    "Every trade pays 8% (never more than 10%, and changes wait 2 days): 4% to the team, 2% to key holders, 2% to the fee vault. A sell within 24h of buying adds up to 4% more for holders.",
    "Holder rewards stream over 3 days to whoever holds keys, pro rata, so buying just before a payout earns only what streams while you hold. Anyone can add to them.",
    "Only the team can buy for the first 3 minutes; at most 5 keys (and 10% of supply) per buy; selling opens 30 minutes after your last buy. Keys can't be transferred.",
  ];
  return (
    <Section id="contracts" index="05" title="Contracts & guarantees">
      <div className="grid gap-5 lg:grid-cols-2">
        <ul className="space-y-2 text-[13.5px] leading-relaxed text-soft">
          {rules.map((r) => (
            <li key={r} className="flex gap-2.5">
              <span className="num text-gold">›</span>
              {r}
            </li>
          ))}
        </ul>
        <div className="divide-y divide-line self-start border border-line">
          {rows.map(([label, addr]) => (
            <div key={label} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-3.5 py-2.5">
              <span className="text-[13px] text-soft">{label}</span>
              {addr ? (
                <a href={explorerAddress(addr)} target="_blank" rel="noreferrer" className="num break-all text-[11.5px] text-sea hover:underline">
                  {addr} ↗
                </a>
              ) : (
                <span className="num text-[11.5px] text-dim">at launch</span>
              )}
            </div>
          ))}
        </div>
      </div>
    </Section>
  );
}
