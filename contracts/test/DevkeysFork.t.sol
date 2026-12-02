// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {KeysFeeVault} from "../src/KeysFeeVault.sol";
import {Devkeys} from "../src/Devkeys.sol";

/// Key markets for live Montra coins on a fork of Elysium. Skipped unless ELYSIUM_RPC_URL is set.
///   ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract DevkeysFork -vv
contract DevkeysForkTest is Test {
    address constant ROOM = 0x431387f7f22370553B15cC561cD325CFd0b70ac1;
    address constant ROOM_CREATOR = 0xB08Abe37b9Dd68cc6916061f05b8e75C4c5B5f31;

    function setUp() public {
        string memory url = vm.envOr("ELYSIUM_RPC_URL", string(""));
        if (bytes(url).length == 0) vm.skip(true);
        vm.createSelectFork(url);
    }

    function test_realCreatorOpensRoomsMarket() public {
        KeysFeeVault vault = new KeysFeeVault(address(this), address(this));
        Devkeys keys = new Devkeys(address(this), address(vault), 0.01 ether);
        address fan = makeAddr("fan");
        vm.deal(fan, 5 ether);
        vm.deal(ROOM_CREATOR, 5 ether);
        // Someone pretending to be $ROOM's team can't open its market.
        vm.prank(fan);
        vm.expectRevert(Devkeys.NotCreator.selector);
        keys.open{value: 1 ether}(ROOM);
        // The wallet $ROOM itself names as creator can (EIP-7702 code on it doesn't matter: msg.sender is checked).
        vm.etch(ROOM_CREATOR, "");
        vm.prank(ROOM_CREATOR);
        keys.open{value: 1 ether}(ROOM);
        assertEq(keys.balanceOf(ROOM, ROOM_CREATOR), 1);
        vm.warp(block.timestamp + 3 minutes);
        uint256 cost = keys.getBuyPriceAfterFee(ROOM, 1);
        vm.prank(fan);
        keys.buy{value: cost}(ROOM, 1);
        emit log_named_decimal_uint("key 2 cost incl. 8% fees (HYPE)", cost, 18);
        // The creator shares 1 HYPE of earnings; after the stream the fan (half the keys) has about half of it.
        vm.prank(ROOM_CREATOR);
        keys.addRewards{value: 1 ether}(ROOM);
        vm.warp(block.timestamp + 3 days);
        uint256 got = keys.pendingRewards(ROOM, fan);
        emit log_named_decimal_uint("fan's rewards after 3 days (HYPE)", got, 18);
        assertGt(got, 0.5 ether);
        assertLt(got, 0.51 ether);
        keys.withdraw(address(vault));
        assertGt(address(vault).balance, 0);
    }
}
