/**
 * Every setting for the Devkeys site lives here. Until Devkeys' address is set, the site shows its pre-launch state.
 */

export const SITE = {
  brand: {
    name: "Devkeys",
    ticker: "KEYS",
    tagline:
      "Keys for the team behind any Montra coin on Elysium. Only a coin's creator can open its market; key holders share the fees and whatever the creator shares with them.",
  },

  /** On-chain addresses on Elysium mainnet (chain 99901). Empty = not deployed yet. */
  addresses: {
    devkeys: "0x112eDa3cFc4CfFFf28A4E4e52DE8AB9B5CDD1198" as `0x${string}` | "",
    feeVault: "0x31647D5d43beaEE023152cfb5c027e0C7380f6f2" as `0x${string}` | "",
    /** The $KEYS token, once launched on Montra. */
    token: "0x1f34f8036793685f5d1b9298787da9d636564299" as `0x${string}` | "",
  },
  /** Block Devkeys was deployed at. */
  deployBlock: 15585063,

  /** ElyNames on Elysium, for showing names next to wallets. */
  elyNames: {
    resolver: "0xa4E247B5ACE7c8dCD0215018B296e6FBE2AD0B25" as `0x${string}`,
    reverse: "0xCa82F7456C08E7412F5F861D1eBA488428D9f283" as `0x${string}`,
  },

  /** How ipfs:// links (coin metadata and images) are fetched. */
  ipfsGateway: "https://ipfs.io/ipfs/",
  /** Slippage allowed when selling keys, in percent (the price can move if someone trades first). */
  sellSlippage: 2,
  /** Quick picks when sharing HYPE with a market's key holders. */
  shareAmounts: ["0.1", "0.5", "1"],
  /** How many of the newest markets the home page lists. */
  marketsShown: 60,

  links: {
    /** The site's own address: share cards and links on X point here. NEXT_PUBLIC_SITE_URL overrides it. */
    site: process.env.NEXT_PUBLIC_SITE_URL || "https://devkeys.example",
    montraTrade: "https://montramarkets.xyz",
    x: "",
    telegram: "",
  },
} as const;

/** Elysium mainnet (Kinetiq's Hyperliquid L2). */
export const ELYSIUM = {
  id: 99901,
  name: "Elysium",
  rpc: process.env.NEXT_PUBLIC_ELYSIUM_RPC_URL || "https://rpc.elysium.kinetiq.xyz",
  explorer: "https://elysium.kinetiq.xyz/explorer",
  multicall3: "0xcA11bde05977b3631167028862bE2a173976CA11" as `0x${string}`,
} as const;

/** Live once Devkeys' address is set. */
export const IS_LIVE = Boolean(SITE.addresses.devkeys);
