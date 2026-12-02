// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @notice Montra coins expose the wallet that launched them.
interface ICreatorToken {
    function creator() external view returns (address);
}

/**
 * @title Devkeys
 * @notice Bonding-curve keys for the team behind any coin launched on Montra. One key market per coin; only the
 *         wallet the coin names as its creator can open it, and it buys and locks key 1 when it does.
 *
 *         Price of the next key at supply s:  P(s) = P0 + 0.075·P0·s + 0.001·P0·min(s, 40)²   (HYPE)
 *
 *         Fees on every buy and sell (starting values, capped in bytecode at 10% together, changed only after a
 *         2-day timelock): creator 4% · holders 2% · protocol 2%. A sell within 24h of the seller's last buy also
 *         pays a flip fee that starts at 4% and falls to 0 over the day; it all goes to holders.
 *
 *         Holder rewards (the holders' share, flip fees, and anything anyone deposits, such as the creator sharing
 *         their swap-fee earnings) stream to current key holders pro rata over 3 days, so buying right before a
 *         deposit only earns what streams while you hold.
 *
 *         Guards: only the creator can buy for the first 3 minutes of a market; at most 5 keys and 10% of supply per
 *         buy; a 30-minute sell cooldown after a wallet's last buy. Keys can't be transferred.
 *
 *         Creator and protocol fees are credited to `owed` and paid with `withdraw(account)`, which anyone may call
 *         and which always pays that account.
 */
contract Devkeys is Ownable2Step, ReentrancyGuard {
    // ---------------------------------------------------------------- curve
    /// @notice Price of the first key, in HYPE. Set at deploy.
    uint256 public immutable P0;
    uint256 public immutable ALPHA;
    uint256 public immutable BETA;
    uint256 public constant CAP = 40;

    // ---------------------------------------------------------------- fees
    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_BASE_FEE_BPS = 1_000;
    uint256 public constant FLIP_FEE_BPS = 400;
    uint256 public constant FLIP_WINDOW = 24 hours;
    uint256 public constant FEE_TIMELOCK = 2 days;

    // ---------------------------------------------------------------- guards
    uint256 public constant MAX_KEYS_PER_TX = 5;
    uint256 public constant SELL_COOLDOWN = 30 minutes;
    uint256 public constant CREATOR_WINDOW = 3 minutes;
    uint256 public constant REWARD_DURATION = 3 days;

    uint256 private constant ACC = 1e18;

    struct Fees {
        uint16 creatorBps;
        uint16 holdersBps;
        uint16 protocolBps;
    }

    struct PendingFees {
        Fees fees;
        uint64 eta;
    }

    struct Split {
        uint256 creator;
        uint256 holders;
        uint256 protocol;
        uint256 flip;
    }

    struct Market {
        address creator;
        uint64 createdAt;
        uint32 supply;
        uint32 holders;
        uint64 periodFinish;
        uint64 lastUpdate;
        uint256 rewardRate; // wei per second, scaled by 1e18
        uint256 rewardPerKey; // accumulated, scaled by 1e18
        uint256 volume; // HYPE through the curve, before fees
        uint256 rewardsAdded; // all HYPE ever added to holder rewards
    }

    Fees public fees = Fees({creatorBps: 400, holdersBps: 200, protocolBps: 200});
    PendingFees public pendingFees;
    address public protocolRecipient;

    mapping(address coin => Market) internal _markets;
    mapping(address coin => mapping(address holder => uint256)) public balanceOf;
    mapping(address coin => mapping(address holder => uint64)) public lastBuyAt;
    mapping(address coin => mapping(address holder => uint256)) internal _paidPerKey;
    mapping(address coin => mapping(address holder => uint256)) internal _accrued;
    mapping(address holder => address[]) internal _held;
    mapping(address coin => mapping(address holder => bool)) internal _everHeld;
    /// @notice Creator and protocol fees waiting to be paid out.
    mapping(address account => uint256) public owed;
    mapping(address account => uint256) public earned;

    address[] public coins;

    // ---------------------------------------------------------------- events
    event MarketOpened(address indexed coin, address indexed creator);
    event KeysBought(
        address indexed coin,
        address indexed buyer,
        uint256 amount,
        uint256 cost,
        uint256 creatorFee,
        uint256 holdersFee,
        uint256 protocolFee,
        uint256 supply
    );
    event KeysSold(
        address indexed coin,
        address indexed seller,
        uint256 amount,
        uint256 proceeds,
        uint256 creatorFee,
        uint256 holdersFee,
        uint256 protocolFee,
        uint256 flipFee,
        uint256 supply
    );
    event RewardsAdded(address indexed coin, address indexed from, uint256 amount, uint256 periodFinish);
    event RewardsClaimed(address indexed coin, address indexed holder, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event FeesProposed(uint16 creatorBps, uint16 holdersBps, uint16 protocolBps, uint64 eta);
    event FeesUpdated(uint16 creatorBps, uint16 holdersBps, uint16 protocolBps);
    event ProtocolRecipientSet(address recipient);

    // ---------------------------------------------------------------- errors
    error MarketExists();
    error NoMarket();
    error NotCreator();
    error ZeroAmount();
    error TooManyKeys(uint256 max);
    error CreatorOnly(uint256 until);
    error NotEnoughHype(uint256 needed);
    error NotEnoughKeys();
    error CreatorKeyLocked();
    error Cooldown(uint256 until);
    error Slippage(uint256 got);
    error FeeTooHigh();
    error NotReady();
    error ZeroAddress();
    error BadStartPrice();
    error NothingOwed();
    error TransferFailed();

    constructor(address owner_, address protocolRecipient_, uint256 startPrice_) Ownable(owner_) {
        if (protocolRecipient_ == address(0)) revert ZeroAddress();
        if (startPrice_ < 1000 || startPrice_ > 1e24) revert BadStartPrice();
        protocolRecipient = protocolRecipient_;
        P0 = startPrice_;
        ALPHA = (startPrice_ * 75) / 1000;
        BETA = startPrice_ / 1000;
    }

    // ================================================================ curve math

    /// @notice Price of the next key when `supply` keys exist.
    function priceAt(uint256 supply) public view returns (uint256) {
        uint256 q = supply < CAP ? supply : CAP;
        return P0 + ALPHA * supply + BETA * q * q;
    }

    /// @notice Sum of P(i) for i in [supply, supply + amount), in closed form.
    function curveCost(uint256 supply, uint256 amount) public view returns (uint256) {
        if (amount == 0) return 0;
        uint256 end = supply + amount;
        uint256 linear = amount * supply + (amount * (amount - 1)) / 2;
        uint256 a = supply < CAP ? supply : CAP;
        uint256 b = end < CAP ? end : CAP;
        uint256 squares = _sumSquares(b) - _sumSquares(a);
        uint256 capped = (end > CAP ? end : CAP) - (supply > CAP ? supply : CAP);
        squares += capped * CAP * CAP;
        return amount * P0 + ALPHA * linear + BETA * squares;
    }

    function _sumSquares(uint256 n) private pure returns (uint256) {
        if (n == 0) return 0;
        return ((n - 1) * n * (2 * n - 1)) / 6;
    }

    // ================================================================ views

    function getMarket(address coin) external view returns (Market memory) {
        return _markets[coin];
    }

    function getMarkets(address[] calldata list) external view returns (Market[] memory out) {
        out = new Market[](list.length);
        for (uint256 i; i < list.length; ++i) {
            out[i] = _markets[list[i]];
        }
    }

    function coinsCount() external view returns (uint256) {
        return coins.length;
    }

    /// @notice Up to `limit` market coins starting at index `start`.
    function coinsPage(uint256 start, uint256 limit) external view returns (address[] memory out) {
        uint256 n = coins.length;
        if (start >= n) return new address[](0);
        uint256 end = start + limit > n ? n : start + limit;
        out = new address[](end - start);
        for (uint256 i = start; i < end; ++i) {
            out[i - start] = coins[i];
        }
    }

    /// @notice Every market `holder` has ever bought keys in (they may hold 0 now).
    function heldBy(address holder) external view returns (address[] memory) {
        return _held[holder];
    }

    function baseFeeBps() public view returns (uint256) {
        Fees memory f = fees;
        return uint256(f.creatorBps) + f.holdersBps + f.protocolBps;
    }

    function getBuyPrice(address coin, uint256 amount) public view returns (uint256) {
        return curveCost(_markets[coin].supply, amount);
    }

    function getSellPrice(address coin, uint256 amount) public view returns (uint256) {
        uint256 supply = _markets[coin].supply;
        if (amount > supply) return 0;
        return curveCost(supply - amount, amount);
    }

    function getBuyPriceAfterFee(address coin, uint256 amount) external view returns (uint256) {
        uint256 price = getBuyPrice(coin, amount);
        return price + (price * baseFeeBps()) / BPS;
    }

    /// @notice What `holder` would receive for selling `amount` keys now, after the base fee and any flip fee.
    function getSellPriceAfterFee(address coin, address holder, uint256 amount) external view returns (uint256) {
        uint256 price = getSellPrice(coin, amount);
        uint256 fee = (price * baseFeeBps()) / BPS + (price * flipFeeBps(coin, holder)) / BPS;
        return price > fee ? price - fee : 0;
    }

    /// @notice The extra sell fee `holder` would pay right now, in basis points.
    function flipFeeBps(address coin, address holder) public view returns (uint256) {
        uint256 last = lastBuyAt[coin][holder];
        if (last == 0) return 0;
        uint256 elapsed = block.timestamp - last;
        if (elapsed >= FLIP_WINDOW) return 0;
        return (FLIP_FEE_BPS * (FLIP_WINDOW - elapsed)) / FLIP_WINDOW;
    }

    /// @notice The most keys a buyer may take in one transaction right now.
    function maxBuy(address coin) public view returns (uint256) {
        uint256 tenth = uint256(_markets[coin].supply) / 10;
        if (tenth < 1) tenth = 1;
        return tenth < MAX_KEYS_PER_TX ? tenth : MAX_KEYS_PER_TX;
    }

    function sellableAt(address coin, address holder) public view returns (uint256) {
        uint256 last = lastBuyAt[coin][holder];
        return last == 0 ? 0 : last + SELL_COOLDOWN;
    }

    function publicFrom(address coin) public view returns (uint256) {
        return uint256(_markets[coin].createdAt) + CREATOR_WINDOW;
    }

    /// @notice Holder rewards `holder` can claim from `coin`'s market right now.
    function pendingRewards(address coin, address holder) public view returns (uint256) {
        Market storage m = _markets[coin];
        uint256 acc = _rewardPerKeyNow(m);
        return _accrued[coin][holder] + (balanceOf[coin][holder] * (acc - _paidPerKey[coin][holder])) / ACC;
    }

    /// @notice HYPE per second currently streaming to `coin`'s key holders (0 once the stream has ended).
    function streamRate(address coin) external view returns (uint256) {
        Market storage m = _markets[coin];
        return block.timestamp < m.periodFinish ? m.rewardRate / ACC : 0;
    }

    function _rewardPerKeyNow(Market storage m) private view returns (uint256) {
        if (m.supply == 0) return m.rewardPerKey;
        uint256 until = block.timestamp < m.periodFinish ? block.timestamp : m.periodFinish;
        if (until <= m.lastUpdate) return m.rewardPerKey;
        return m.rewardPerKey + ((until - m.lastUpdate) * m.rewardRate) / m.supply;
    }

    // ================================================================ trading

    /// @notice Opens `coin`'s key market. Only the wallet the coin names as its creator can; buys and locks key 1.
    function open(address coin) external payable nonReentrant {
        Market storage m = _markets[coin];
        if (m.supply > 0) revert MarketExists();
        if (coin.code.length == 0 || _creatorOf(coin) != msg.sender || msg.sender == address(0)) revert NotCreator();
        m.creator = msg.sender;
        m.createdAt = uint64(block.timestamp);
        m.lastUpdate = uint64(block.timestamp);
        coins.push(coin);
        emit MarketOpened(coin, msg.sender);
        _buy(coin, msg.sender, 1);
    }

    /// @notice Buys `amount` keys. Send at least getBuyPriceAfterFee; anything extra is refunded.
    function buy(address coin, uint256 amount) external payable nonReentrant {
        Market storage m = _markets[coin];
        if (m.supply == 0) revert NoMarket();
        if (msg.sender != m.creator && block.timestamp < publicFrom(coin)) revert CreatorOnly(publicFrom(coin));
        uint256 max = maxBuy(coin);
        if (amount > max) revert TooManyKeys(max);
        _buy(coin, msg.sender, amount);
    }

    /// @notice Sells `amount` keys back to the curve for at least `minProceeds` HYPE.
    function sell(address coin, uint256 amount, uint256 minProceeds) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        Market storage m = _markets[coin];
        if (m.supply == 0) revert NoMarket();
        uint256 bal = balanceOf[coin][msg.sender];
        if (bal < amount) revert NotEnoughKeys();
        if (msg.sender == m.creator && bal - amount < 1) revert CreatorKeyLocked();
        uint256 until = sellableAt(coin, msg.sender);
        if (block.timestamp < until) revert Cooldown(until);

        _updateRewards(coin, msg.sender);

        uint256 price = curveCost(m.supply - amount, amount);
        Split memory x = _split(price, flipFeeBps(coin, msg.sender));
        uint256 proceeds = price - x.creator - x.holders - x.protocol - x.flip;
        if (proceeds < minProceeds) revert Slippage(proceeds);

        balanceOf[coin][msg.sender] = bal - amount;
        if (bal == amount) m.holders -= 1;
        m.supply -= uint32(amount);
        m.volume += price;
        _credit(m.creator, x.creator);
        _credit(protocolRecipient, x.protocol);
        _addRewards(coin, x.holders + x.flip);

        emit KeysSold(coin, msg.sender, amount, proceeds, x.creator, x.holders, x.protocol, x.flip, m.supply);
        _send(msg.sender, proceeds);
    }

    function _buy(address coin, address buyer, uint256 amount) private {
        if (amount == 0) revert ZeroAmount();
        Market storage m = _markets[coin];
        _updateRewards(coin, buyer);

        uint256 price = curveCost(m.supply, amount);
        Split memory x = _split(price, 0);
        uint256 total = price + x.creator + x.holders + x.protocol;
        if (msg.value < total) revert NotEnoughHype(total);

        if (balanceOf[coin][buyer] == 0) m.holders += 1;
        balanceOf[coin][buyer] += amount;
        lastBuyAt[coin][buyer] = uint64(block.timestamp);
        if (!_everHeld[coin][buyer]) {
            _everHeld[coin][buyer] = true;
            _held[buyer].push(coin);
        }
        m.supply += uint32(amount);
        m.volume += price;
        _credit(m.creator, x.creator);
        _credit(protocolRecipient, x.protocol);
        _addRewards(coin, x.holders);

        emit KeysBought(coin, buyer, amount, price, x.creator, x.holders, x.protocol, m.supply);
        if (msg.value > total) _send(buyer, msg.value - total);
    }

    // ================================================================ holder rewards

    /// @notice Adds HYPE to `coin`'s holder rewards, streamed to its key holders over 3 days. Anyone may call: this
    ///         is how a creator shares their swap-fee earnings with holders.
    function addRewards(address coin) external payable nonReentrant {
        if (_markets[coin].supply == 0) revert NoMarket();
        if (msg.value == 0) revert ZeroAmount();
        _addRewards(coin, msg.value);
    }

    function claimRewards(address coin) external nonReentrant returns (uint256 amount) {
        _updateRewards(coin, msg.sender);
        amount = _accrued[coin][msg.sender];
        if (amount == 0) revert NothingOwed();
        _accrued[coin][msg.sender] = 0;
        emit RewardsClaimed(coin, msg.sender, amount);
        _send(msg.sender, amount);
    }

    /// @notice Pays `account` its creator or protocol fees. Anyone may call; it always pays that account.
    function withdraw(address account) external nonReentrant returns (uint256 amount) {
        amount = owed[account];
        if (amount == 0) revert NothingOwed();
        owed[account] = 0;
        emit Withdrawn(account, amount);
        _send(account, amount);
    }

    function _split(uint256 price, uint256 flipBps) private view returns (Split memory x) {
        Fees memory f = fees;
        x.creator = (price * f.creatorBps) / BPS;
        x.holders = (price * f.holdersBps) / BPS;
        x.protocol = (price * f.protocolBps) / BPS;
        x.flip = (price * flipBps) / BPS;
    }

    function _credit(address account, uint256 amount) private {
        owed[account] += amount;
        earned[account] += amount;
    }

    function _updateRewards(address coin, address holder) private {
        Market storage m = _markets[coin];
        uint256 acc = _rewardPerKeyNow(m);
        m.rewardPerKey = acc;
        uint256 now_ = block.timestamp < m.periodFinish ? block.timestamp : m.periodFinish;
        if (now_ > m.lastUpdate) m.lastUpdate = uint64(now_);
        uint256 bal = balanceOf[coin][holder];
        if (bal > 0) _accrued[coin][holder] += (bal * (acc - _paidPerKey[coin][holder])) / ACC;
        _paidPerKey[coin][holder] = acc;
    }

    /// @dev Restarts the stream with `amount` plus whatever had not streamed yet, spread over REWARD_DURATION.
    function _addRewards(address coin, uint256 amount) private {
        if (amount == 0) return;
        Market storage m = _markets[coin];
        m.rewardPerKey = _rewardPerKeyNow(m);
        uint256 total = amount * ACC;
        if (block.timestamp < m.periodFinish) total += (m.periodFinish - block.timestamp) * m.rewardRate;
        m.rewardRate = total / REWARD_DURATION;
        m.lastUpdate = uint64(block.timestamp);
        m.periodFinish = uint64(block.timestamp + REWARD_DURATION);
        m.rewardsAdded += amount;
        emit RewardsAdded(coin, msg.sender, amount, m.periodFinish);
    }

    // ================================================================ admin

    /// @notice Proposes new fee splits. They take effect after FEE_TIMELOCK and never above MAX_BASE_FEE_BPS.
    function proposeFees(uint16 creatorBps, uint16 holdersBps, uint16 protocolBps) external onlyOwner {
        if (uint256(creatorBps) + holdersBps + protocolBps > MAX_BASE_FEE_BPS) revert FeeTooHigh();
        uint64 eta = uint64(block.timestamp + FEE_TIMELOCK);
        pendingFees = PendingFees(Fees(creatorBps, holdersBps, protocolBps), eta);
        emit FeesProposed(creatorBps, holdersBps, protocolBps, eta);
    }

    function executeFees() external {
        PendingFees memory p = pendingFees;
        if (p.eta == 0 || block.timestamp < p.eta) revert NotReady();
        fees = p.fees;
        delete pendingFees;
        emit FeesUpdated(p.fees.creatorBps, p.fees.holdersBps, p.fees.protocolBps);
    }

    function setProtocolRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert ZeroAddress();
        protocolRecipient = recipient;
        emit ProtocolRecipientSet(recipient);
    }

    function _creatorOf(address coin) private view returns (address) {
        try ICreatorToken(coin).creator() returns (address c) {
            return c;
        } catch {
            return address(0);
        }
    }

    function _send(address to, uint256 amount) private {
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
