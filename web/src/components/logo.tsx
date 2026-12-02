import { SITE } from "@/config/site";

/** The Devkeys mark: a key, its bow (violet ring) and bit (lime). Drawn on a 64 grid. */
export const BOW = "M24 14a10 10 0 1 1 0 20a10 10 0 1 1 0-20z";
export const BIT = "M31 31l21 21M43 43l-6 6M49 49l-5 5";

export function LogoMark({ size = 32, glow = false }: { size?: number; glow?: boolean }) {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-hidden="true" style={glow ? { filter: "drop-shadow(0 0 10px rgba(167,139,250,0.45))" } : undefined}>
      <path d={BOW} stroke="#A78BFA" strokeWidth="6" />
      <path d={BIT} stroke="#A3E635" strokeWidth="6" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

/** The brand name as a logo, in violet. */
export function Wordmark({ className = "" }: { className?: string }) {
  return <span className={`font-semibold tracking-tight text-gold ${className}`}>{SITE.brand.name}</span>;
}
