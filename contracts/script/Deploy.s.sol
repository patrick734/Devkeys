// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {KeysFeeVault} from "../src/KeysFeeVault.sol";
import {Devkeys} from "../src/Devkeys.sol";

/**
 * Deploys Devkeys on Elysium mainnet: the fee vault (the protocol's share of key-trade fees is paid there) and the key
 * markets. The first key of every market costs KEY_START_PRICE (0.01 HYPE by default).
 *
 *   forge script script/Deploy.s.sol --rpc-url <elysium rpc> --broadcast --account <keystore>
 */
contract Deploy is Script {
    function run() external returns (KeysFeeVault vault, Devkeys keys) {
        if (block.chainid != 99901 && !vm.envOr("ALLOW_OTHER_CHAIN", false)) {
            revert("Not Elysium mainnet (chain 99901)");
        }
        vm.startBroadcast();
        address owner = vm.envOr("OWNER", msg.sender);
        address treasury = vm.envOr("TREASURY", owner);
        uint256 startPrice = vm.envOr("KEY_START_PRICE", uint256(0.01 ether));
        vault = new KeysFeeVault(owner, treasury);
        keys = new Devkeys(owner, address(vault), startPrice);
        vm.stopBroadcast();
        console2.log("KeysFeeVault:", address(vault));
        console2.log("Devkeys:     ", address(keys));
        console2.log("Owner:", owner, "Treasury:", treasury);
        console2.log("Key start price (wei):", startPrice);
        console2.log("Deployed at block (approx):", block.number);
    }
}
