import { Contracts } from "@/components/contracts";
import { Footer } from "@/components/footer";
import { Header } from "@/components/header";
import { Lookup } from "@/components/lookup";
import { MarketList, MyKeys } from "@/components/markets";

export default function Home() {
  return (
    <div id="top">
      <Header />
      <main className="mx-auto max-w-[1240px] space-y-4 px-4 pb-16 sm:px-6">
        <div className="py-8 sm:py-12">
          <span className="label !text-sea">Team keys on Elysium mainnet</span>
          <h1 className="mt-3 max-w-[900px] text-[32px] font-semibold leading-[1.08] tracking-tight sm:text-[48px]">
            Back the team. <span className="text-gold">Share what they earn.</span>
          </h1>
          <p className="mt-4 max-w-[720px] text-[15px] leading-relaxed text-soft">
            Every coin launched on Montra can have a key market, opened only by the wallet that launched it. Keys get pricier as more are bought. Key holders earn 2% of every key
            trade plus whatever the team shares with them, streamed over three days, and the team earns 4%.
          </p>
        </div>
        <Lookup />
        <MarketList index="02" />
        <MyKeys index="03" />
        <Contracts />
      </main>
      <Footer />
    </div>
  );
}
