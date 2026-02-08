// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/Oracle.sol";

contract OracleTest is Test {
    Oracle oracle;
    address reporter1 = makeAddr("r1");
    address reporter2 = makeAddr("r2");
    address alice = makeAddr("alice");

    function setUp() public {
        oracle = new Oracle("ETH/USD", 8, 1 hours, 1);
        oracle.addReporter(reporter1);
    }

    // ─── Constructor ─────────────────────────────────────────────────
    function test_constructor() public view {
        assertEq(oracle.owner(), address(this));
        assertEq(oracle.decimals(), 8);
        assertEq(oracle.heartbeat(), 1 hours);
        assertEq(oracle.minReporters(), 1);
        assertEq(oracle.deviationThreshold(), 100);
    }

    function test_constructor_zeroHeartbeat() public {
        vm.expectRevert(bytes("zero heartbeat"));
        new Oracle("X", 8, 0, 1);
    }

    function test_constructor_zeroMinReporters() public {
        vm.expectRevert(bytes("zero min reporters"));
        new Oracle("X", 8, 1 hours, 0);
    }

    // ─── Reporters ───────────────────────────────────────────────────
    function test_addReporter() public {
        oracle.addReporter(reporter2);
        assertTrue(oracle.reporters(reporter2));
        assertEq(oracle.reporterCount(), 2);
    }

    function test_addReporter_zero() public {
        vm.expectRevert(bytes("zero address"));
        oracle.addReporter(address(0));
    }

    function test_addReporter_duplicate() public {
        vm.expectRevert(bytes("already reporter"));
        oracle.addReporter(reporter1);
    }

    function test_addReporter_notOwner() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        oracle.addReporter(alice);
    }

    function test_removeReporter() public {
        oracle.removeReporter(reporter1);
        assertFalse(oracle.reporters(reporter1));
        assertEq(oracle.reporterCount(), 0);
    }

    function test_removeReporter_notReporter() public {
        vm.expectRevert(bytes("not reporter"));
        oracle.removeReporter(alice);
    }

    // ─── Submit Report ───────────────────────────────────────────────
    function test_submitReport() public {
        vm.prank(reporter1);
        oracle.submitReport(200000000000); // $2000.00

        (int256 price, uint256 ts, uint256 rid) = oracle.latestPrice();
        assertEq(price, 200000000000);
        assertEq(ts, block.timestamp);
        assertEq(rid, 0);
        assertEq(oracle.currentRound(), 1);
    }

    function test_submitReport_notReporter() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not reporter"));
        oracle.submitReport(100);
    }

    function test_submitReport_nonPositive() public {
        vm.prank(reporter1);
        vm.expectRevert(bytes("non-positive price"));
        oracle.submitReport(0);
    }

    function test_submitReport_alreadyReported() public {
        // Use 2-reporter oracle so round doesn't auto-finalize
        Oracle o2 = new Oracle("X", 8, 1 hours, 2);
        o2.addReporter(reporter1);
        o2.addReporter(reporter2);

        vm.startPrank(reporter1);
        o2.submitReport(100);
        vm.expectRevert(bytes("already reported"));
        o2.submitReport(200);
        vm.stopPrank();
    }

    function test_submitReport_multipleRounds() public {
        vm.prank(reporter1);
        oracle.submitReport(100);
        vm.prank(reporter1);
        oracle.submitReport(200);

        (int256 price,,) = oracle.latestPrice();
        assertEq(price, 200);
        assertEq(oracle.currentRound(), 2);
    }

    function test_submitReport_multiReporter() public {
        Oracle o2 = new Oracle("X", 8, 1 hours, 2);
        o2.addReporter(reporter1);
        o2.addReporter(reporter2);

        vm.prank(reporter1);
        o2.submitReport(100);
        // Not finalized yet
        assertEq(o2.currentRound(), 0);

        vm.prank(reporter2);
        o2.submitReport(200);
        // Now finalized
        assertEq(o2.currentRound(), 1);
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_latestPrice_noData() public {
        vm.expectRevert(bytes("no data"));
        oracle.latestPrice();
    }

    function test_isStale_noData() public view {
        assertTrue(oracle.isStale());
    }

    function test_isStale_fresh() public {
        vm.prank(reporter1);
        oracle.submitReport(100);
        assertFalse(oracle.isStale());
    }

    function test_isStale_old() public {
        vm.prank(reporter1);
        oracle.submitReport(100);
        vm.warp(block.timestamp + 2 hours);
        assertTrue(oracle.isStale());
    }

    // ─── Config ──────────────────────────────────────────────────────
    function test_setDeviationThreshold() public {
        oracle.setDeviationThreshold(500);
        assertEq(oracle.deviationThreshold(), 500);
    }

    function test_setDeviationThreshold_max() public {
        vm.expectRevert(bytes("max 100%"));
        oracle.setDeviationThreshold(10001);
    }

    function test_setHeartbeat() public {
        oracle.setHeartbeat(2 hours);
        assertEq(oracle.heartbeat(), 2 hours);
    }

    function test_setHeartbeat_zero() public {
        vm.expectRevert(bytes("zero heartbeat"));
        oracle.setHeartbeat(0);
    }

    function test_transferOwnership() public {
        oracle.transferOwnership(alice);
        assertEq(oracle.owner(), alice);
    }

    function test_transferOwnership_zero() public {
        vm.expectRevert(bytes("zero address"));
        oracle.transferOwnership(address(0));
    }

    function test_transferOwnership_notOwner() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        oracle.transferOwnership(alice);
    }
}
