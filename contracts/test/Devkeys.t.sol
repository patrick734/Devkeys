// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Devkeys} from "../src/Devkeys.sol";

contract MockCoin {
    address public creator;

    constructor(address creator_) {
        creator = creator_;
    }
}

contract DevkeysTest is Test {
    Devkeys keys;
    address owner = makeAddr("owner");
    address protocol = makeAddr("protocol");
    address host = makeAddr("host");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address coin;
    address subj;

    function setUp() public {
        vm.warp(1_800_000_000);
        keys = new Devkeys(owner, protocol, 0.002 ether);
        coin = address(new MockCoin(host));
        subj = coin;
        vm.deal(host, 100 ether);
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    // ------------------------------------------------------------ helpers

    function _create() internal {
        vm.prank(host);
        keys.open{value: 1 ether}(coin);
    }

    function _open() internal {
        _create();
        vm.warp(vm.getBlockTimestamp() + keys.CREATOR_WINDOW());
    }

    function _buy(address who, uint256 amount) internal {
        uint256 cost = keys.getBuyPriceAfterFee(subj, amount);
        vm.prank(who);
        keys.buy{value: cost}(subj, amount);
    }

    /// Grow supply one key at a time from fresh wallets, so max-buy and cooldowns don't get in the way.
    function _grow(uint256 to) internal {
        uint256 i;
        while (keys.getMarket(subj).supply < to) {
            address w = address(uint160(0x10000 + i++));
            vm.deal(w, 10 ether);
            _buy(w, 1);
        }
    }

    function _loop(uint256 supply, uint256 amount) internal view returns (uint256 sum) {
        for (uint256 i; i < amount; i++) sum += keys.priceAt(supply + i);
    }

    // ------------------------------------------------------------ curve

    function test_curveMatchesPlanTable() public view {
        // Key n is priced at supply n - 1; cumulative 1..n is curveCost(0, n).
        uint256[9] memory n = [uint256(1), 2, 5, 10, 20, 40, 60, 80, 100];
        uint256[9] memory price = [uint256(0.002 ether), 0.002152 ether, 0.002632 ether, 0.003512 ether, 0.005572 ether, 0.010892 ether, 0.01405 ether, 0.01705 ether, 0.02005 ether];
        uint256[9] memory cum = [uint256(0.002 ether), 0.004152 ether, 0.01156 ether, 0.02732 ether, 0.07344 ether, 0.23808 ether, 0.49058 ether, 0.80308 ether, 1.17558 ether];
        for (uint256 i; i < 9; i++) {
            assertEq(keys.priceAt(n[i] - 1), price[i], "price");
            assertEq(keys.curveCost(0, n[i]), cum[i], "cumulative");
        }
    }

    function testFuzz_closedFormMatchesLoop(uint16 supply, uint8 amount) public view {
        uint256 s = bound(supply, 0, 5_000);
        uint256 a = bound(amount, 0, 60);
        assertEq(keys.curveCost(s, a), _loop(s, a));
    }

    // ------------------------------------------------------------ create

    function test_createBuysAndLocksFirstKey() public {
        uint256 before = host.balance;
        _create();
        assertEq(keys.balanceOf(subj, host), 1);
        assertEq(keys.getMarket(subj).supply, 1);
        // Paid key 1 plus 8% and got the rest of the 1 ETH back.
        assertEq(before - host.balance, 0.002 ether * 108 / 100);
        assertEq(keys.getMarket(subj).creator, host);
        assertEq(keys.getMarket(subj).holders, 1);

        vm.warp(vm.getBlockTimestamp() + 1 days);
        vm.prank(host);
        vm.expectRevert(Devkeys.CreatorKeyLocked.selector);
        keys.sell(subj, 1, 0);
    }

    function test_cannotCreateTwice() public {
        _create();
        vm.prank(host);
        vm.expectRevert(Devkeys.MarketExists.selector);
        keys.open{value: 1 ether}(coin);
    }

    function test_buyNeedsMarket() public {
        vm.prank(alice);
        vm.expectRevert(Devkeys.NoMarket.selector);
        keys.buy{value: 1 ether}(subj, 1);
    }

    // ------------------------------------------------------------ guards

    function test_sniperWindowOnlyCreator() public {
        _create();
        uint256 cost = keys.getBuyPriceAfterFee(subj, 1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Devkeys.CreatorOnly.selector, keys.publicFrom(subj)));
        keys.buy{value: cost}(subj, 1);

        // The creator can still buy inside the window.
        _buy(host, 1);
        assertEq(keys.balanceOf(subj, host), 2);

        vm.warp(keys.publicFrom(subj));
        _buy(alice, 1);
        assertEq(keys.balanceOf(subj, alice), 1);
    }

    function test_maxBuy() public {
        _open();
        assertEq(keys.maxBuy(subj), 1);
        uint256 cost = keys.getBuyPriceAfterFee(subj, 2);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Devkeys.TooManyKeys.selector, 1));
        keys.buy{value: cost}(subj, 2);

        _grow(20);
        assertEq(keys.maxBuy(subj), 2);
        _grow(49);
        assertEq(keys.maxBuy(subj), 4);
        _grow(50);
        assertEq(keys.maxBuy(subj), 5);
        _grow(200);
        assertEq(keys.maxBuy(subj), 5);
    }

    function test_sellCooldown() public {
        _open();
        _buy(alice, 1);
        uint256 until = vm.getBlockTimestamp() + 30 minutes;
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Devkeys.Cooldown.selector, until));
        keys.sell(subj, 1, 0);

        vm.warp(until);
        vm.prank(alice);
        keys.sell(subj, 1, 0);
        assertEq(keys.balanceOf(subj, alice), 0);
    }

    function test_flipFeeDecays() public {
        _open();
        _buy(alice, 1);
        assertEq(keys.flipFeeBps(subj, alice), 400);
        vm.warp(vm.getBlockTimestamp() + 6 hours);
        assertEq(keys.flipFeeBps(subj, alice), 300);
        vm.warp(vm.getBlockTimestamp() + 6 hours);
        assertEq(keys.flipFeeBps(subj, alice), 200);
        vm.warp(vm.getBlockTimestamp() + 12 hours);
        assertEq(keys.flipFeeBps(subj, alice), 0);
    }

    function test_sellPaysCurveMinusFees() public {
        _open();
        _buy(alice, 1);
        vm.warp(vm.getBlockTimestamp() + 12 hours); // flip fee 2%
        uint256 price = keys.getSellPrice(subj, 1);
        uint256 expected = price - (price * 800) / 10_000 - (price * 200) / 10_000;
        assertEq(keys.getSellPriceAfterFee(subj, alice, 1), expected);

        uint256 before = alice.balance;
        vm.prank(alice);
        keys.sell(subj, 1, expected);
        assertEq(alice.balance - before, expected);
    }

    function test_sellSlippage() public {
        _open();
        _buy(alice, 1);
        vm.warp(vm.getBlockTimestamp() + 2 days);
        uint256 out = keys.getSellPriceAfterFee(subj, alice, 1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Devkeys.Slippage.selector, out));
        keys.sell(subj, 1, out + 1);
    }

    function test_buyRefundsExcessAndRejectsShort() public {
        _open();
        uint256 cost = keys.getBuyPriceAfterFee(subj, 1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Devkeys.NotEnoughHype.selector, cost));
        keys.buy{value: cost - 1}(subj, 1);

        uint256 before = alice.balance;
        vm.prank(alice);
        keys.buy{value: cost + 1 ether}(subj, 1);
        assertEq(before - alice.balance, cost);
    }

    // ------------------------------------------------------------ fees

    function test_feesOwedAndWithdrawn() public {
        _open();
        _buy(alice, 1);
        uint256 price = keys.priceAt(1);
        uint256 hostFirst = (keys.priceAt(0) * 400) / 10_000;
        assertEq(keys.owed(host), hostFirst + (price * 400) / 10_000);
        assertEq(keys.owed(protocol), (keys.priceAt(0) * 200) / 10_000 + (price * 200) / 10_000);

        uint256 before = protocol.balance;
        vm.prank(alice); // anyone can pay it out
        keys.withdraw(protocol);
        assertEq(protocol.balance - before, (keys.priceAt(0) * 200) / 10_000 + (price * 200) / 10_000);
        assertEq(keys.owed(protocol), 0);
    }

    function test_feeTimelockAndCap() public {
        vm.prank(owner);
        vm.expectRevert(Devkeys.FeeTooHigh.selector);
        keys.proposeFees(500, 300, 300);

        vm.prank(owner);
        keys.proposeFees(300, 200, 300);
        vm.expectRevert(Devkeys.NotReady.selector);
        keys.executeFees();

        vm.warp(vm.getBlockTimestamp() + 2 days);
        keys.executeFees();
        (uint16 c, uint16 p, uint16 r) = keys.fees();
        assertEq(c, 300);
        assertEq(p, 200);
        assertEq(r, 300);
    }

    function test_onlyOwnerAdmin() public {
        vm.prank(alice);
        vm.expectRevert();
        keys.proposeFees(100, 100, 100);
        vm.prank(alice);
        vm.expectRevert();
        keys.setProtocolRecipient(alice);
    }

    // ------------------------------------------------------------ room rewards

    function test_rewardsStreamToHolders() public {
        _open();
        _buy(alice, 1);
        // Clear the stream started by the key-trade fees.
        vm.warp(vm.getBlockTimestamp() + 4 days);
        uint256 hostBase = keys.pendingRewards(subj, host);
        uint256 aliceBase = keys.pendingRewards(subj, alice);

        keys.addRewards{value: 3 ether}(subj);
        vm.warp(vm.getBlockTimestamp() + 1 days); // a third of the stream
        assertApproxEqAbs(keys.pendingRewards(subj, host) - hostBase, 0.5 ether, 1e9);
        assertApproxEqAbs(keys.pendingRewards(subj, alice) - aliceBase, 0.5 ether, 1e9);

        vm.warp(vm.getBlockTimestamp() + 2 days);
        assertApproxEqAbs(keys.pendingRewards(subj, alice) - aliceBase, 1.5 ether, 1e9);

        uint256 before = alice.balance;
        vm.prank(alice);
        uint256 got = keys.claimRewards(subj);
        assertEq(alice.balance - before, got);
        assertEq(keys.pendingRewards(subj, alice), 0);
    }

    function test_lateBuyerOnlyEarnsWhileHolding() public {
        _open();
        vm.warp(vm.getBlockTimestamp() + 4 days);
        keys.addRewards{value: 3 ether}(subj);
        vm.warp(vm.getBlockTimestamp() + 2 days); // two thirds streamed to the host alone

        _buy(alice, 1); // buys just before the rest streams
        assertEq(keys.pendingRewards(subj, alice), 0);
        // The 1 ETH still unstreamed (plus her buy's room fee) restarts over 3 days; Alice holds half the keys.
        vm.warp(vm.getBlockTimestamp() + 3 days);
        uint256 alicePending = keys.pendingRewards(subj, alice);
        assertGt(alicePending, 0.5 ether);
        assertLt(alicePending, 0.51 ether);
        // She never sees the 2 ETH that streamed before she bought.
        assertGt(keys.pendingRewards(subj, host), 2.5 ether);
    }

    function test_sellerStopsEarning() public {
        _open();
        _buy(alice, 1);
        vm.warp(vm.getBlockTimestamp() + 4 days);
        vm.prank(alice);
        keys.sell(subj, 1, 0);
        uint256 frozen = keys.pendingRewards(subj, alice);
        keys.addRewards{value: 1 ether}(subj);
        vm.warp(vm.getBlockTimestamp() + 4 days);
        assertEq(keys.pendingRewards(subj, alice), frozen);
        vm.prank(alice);
        keys.claimRewards(subj);
        assertEq(keys.pendingRewards(subj, alice), 0);
    }

    function test_flipFeeGoesToHolderRewards() public {
        _open();
        _buy(alice, 1);
        vm.warp(vm.getBlockTimestamp() + 4 days);
        _buy(bob, 1);
        vm.warp(vm.getBlockTimestamp() + 30 minutes);
        uint256 hostBefore = keys.pendingRewards(subj, host);
        vm.prank(bob);
        keys.sell(subj, 1, 0);
        vm.warp(vm.getBlockTimestamp() + 4 days);
        // Room fee 2% plus a flip fee just under 4% of the sell price, streamed to host and alice.
        uint256 price = keys.priceAt(2);
        uint256 got = keys.pendingRewards(subj, host) - hostBefore;
        assertGt(got, (price * 590) / 10_000 / 2 - 1e9);
    }

    // ------------------------------------------------------------ solvency

    function testFuzz_solvent(uint8 seed) public {
        _open();
        address[4] memory who = [alice, bob, makeAddr("c"), makeAddr("d")];
        for (uint256 i; i < 4; i++) vm.deal(who[i], 100 ether);
        uint256 r = seed;
        for (uint256 step; step < 40; step++) {
            r = uint256(keccak256(abi.encode(r, step)));
            address w = who[r % 4];
            vm.warp(vm.getBlockTimestamp() + (r % 3 hours));
            if (r % 3 == 0 && keys.balanceOf(subj, w) > 0 && vm.getBlockTimestamp() >= keys.sellableAt(subj, w)) {
                vm.prank(w);
                keys.sell(subj, 1, 0);
            } else if (r % 5 == 0) {
                keys.addRewards{value: (r % 1e15) + 1}(subj);
            } else if (r % 7 == 0 && keys.pendingRewards(subj, w) > 0) {
                vm.prank(w);
                keys.claimRewards(subj);
            } else {
                _buy(w, 1);
            }
        }
        vm.warp(vm.getBlockTimestamp() + 4 days);
        // Everyone sells and claims; the contract must cover it all.
        for (uint256 i; i < 4; i++) {
            uint256 b = keys.balanceOf(subj, who[i]);
            if (b > 0) {
                vm.prank(who[i]);
                keys.sell(subj, b, 0);
            }
        }
        // Let the room fees from those last sells finish streaming, then everyone claims.
        vm.warp(vm.getBlockTimestamp() + 4 days);
        for (uint256 i; i < 4; i++) {
            if (keys.pendingRewards(subj, who[i]) == 0) continue;
            vm.prank(who[i]);
            keys.claimRewards(subj);
        }
        vm.prank(host);
        keys.claimRewards(subj);
        keys.withdraw(host);
        keys.withdraw(protocol);
        // Only key 1's reserve and rounding dust are left.
        assertGe(address(keys).balance, keys.priceAt(0));
        assertLt(address(keys).balance, keys.priceAt(0) + 1e6);
    }


    // ------------------------------------------------------------ devkeys: creator-only markets

    function test_onlyTheCoinsCreatorCanOpen() public {
        vm.prank(alice);
        vm.expectRevert(Devkeys.NotCreator.selector);
        keys.open{value: 1 ether}(coin);
        // Not a contract
        vm.prank(host);
        vm.expectRevert(Devkeys.NotCreator.selector);
        keys.open{value: 1 ether}(makeAddr("eoa"));
        // A contract with no creator()
        vm.prank(host);
        vm.expectRevert(Devkeys.NotCreator.selector);
        keys.open{value: 1 ether}(address(keys));
        _create();
        assertEq(keys.coinsCount(), 1);
        assertEq(keys.coinsPage(0, 10)[0], coin);
        assertEq(keys.coinsPage(5, 10).length, 0);
        assertEq(keys.heldBy(host)[0], coin);
    }

    function test_holdersCount_heldBy_volume() public {
        _open();
        _buy(alice, 1);
        _buy(bob, 1);
        assertEq(keys.getMarket(subj).holders, 3);
        vm.warp(vm.getBlockTimestamp() + 1 days);
        vm.prank(alice);
        keys.sell(subj, 1, 0);
        assertEq(keys.getMarket(subj).holders, 2);
        assertEq(keys.heldBy(alice).length, 1); // still listed, now 0 keys
        _buy(alice, 1);
        assertEq(keys.heldBy(alice).length, 1); // not listed twice
        assertEq(keys.getMarket(subj).holders, 3);
        uint256 vol = keys.priceAt(0) + keys.priceAt(1) + keys.priceAt(2) + keys.priceAt(2) + keys.priceAt(2);
        assertEq(keys.getMarket(subj).volume, vol);
    }

    function test_creatorSharesEarnings_andPayoutsAnyoneCanTrigger() public {
        _open();
        _buy(alice, 1);
        vm.warp(vm.getBlockTimestamp() + 4 days);
        uint256 before = keys.pendingRewards(subj, alice);
        // The creator shares 2 HYPE of swap-fee earnings with holders; alice holds half the keys.
        vm.prank(host);
        keys.addRewards{value: 2 ether}(subj);
        assertEq(keys.getMarket(subj).rewardsAdded > 2 ether, true);
        assertApproxEqAbs(keys.streamRate(subj), uint256(2 ether) / 3 days, 1);
        vm.warp(vm.getBlockTimestamp() + 3 days);
        assertEq(keys.streamRate(subj), 0);
        assertApproxEqAbs(keys.pendingRewards(subj, alice) - before, 1 ether, 1e9);
        // The creator's key-trade fees: paid to the creator whoever presses it.
        uint256 owedHost = keys.owed(host);
        uint256 h = host.balance;
        vm.prank(bob);
        keys.withdraw(host);
        assertEq(host.balance - h, owedHost);
        assertEq(keys.earned(host), owedHost);
        vm.expectRevert(Devkeys.NothingOwed.selector);
        keys.withdraw(host);
        vm.prank(bob);
        vm.expectRevert(Devkeys.NothingOwed.selector);
        keys.claimRewards(subj);
        vm.expectRevert(Devkeys.NoMarket.selector);
        keys.addRewards{value: 1 ether}(makeAddr("nomarket"));
    }

    receive() external payable {}

    // ---------------------------------------------------------------- start price (set per chain at deploy)

    function test_startPrice_scalesTheWholeCurve() public {
        Devkeys hype = new Devkeys(owner, protocol, 0.1 ether); // 50x the 0.002 default
        assertEq(hype.P0(), 0.1 ether);
        assertEq(hype.ALPHA(), 0.0075 ether);
        assertEq(hype.BETA(), 0.0001 ether);
        // Same shape: every price is exactly 50x the default curve's.
        for (uint256 s; s < 60; s += 7) assertEq(hype.priceAt(s), keys.priceAt(s) * 50);
        assertEq(hype.curveCost(3, 5), keys.curveCost(3, 5) * 50);
    }

    function test_startPrice_bounds() public {
        vm.expectRevert(Devkeys.BadStartPrice.selector);
        new Devkeys(owner, protocol, 999);
        vm.expectRevert(Devkeys.BadStartPrice.selector);
        new Devkeys(owner, protocol, 1e24 + 1);
    }
}
