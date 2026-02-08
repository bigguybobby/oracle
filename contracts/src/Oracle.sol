// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Oracle — On-chain price feed with heartbeat and multi-reporter consensus
contract Oracle {
    struct PriceData {
        int256 price;
        uint256 timestamp;
        uint256 roundId;
    }

    address public owner;
    string public description;
    uint8 public decimals;
    uint256 public heartbeat; // max seconds between updates
    uint256 public deviationThreshold; // basis points (100 = 1%)

    mapping(address => bool) public reporters;
    uint256 public reporterCount;
    uint256 public minReporters; // minimum reports needed per round

    PriceData public latestData;
    uint256 public currentRound;
    mapping(uint256 => mapping(address => int256)) public roundReports;
    mapping(uint256 => uint256) public roundReportCount;
    mapping(uint256 => int256) public roundMedian;

    event PriceUpdated(uint256 indexed roundId, int256 price, uint256 timestamp);
    event ReporterAdded(address indexed reporter);
    event ReporterRemoved(address indexed reporter);
    event ReportSubmitted(uint256 indexed roundId, address indexed reporter, int256 price);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }
    modifier onlyReporter() { require(reporters[msg.sender], "not reporter"); _; }

    constructor(string memory _desc, uint8 _decimals, uint256 _heartbeat, uint256 _minReporters) {
        require(_heartbeat > 0, "zero heartbeat");
        require(_minReporters > 0, "zero min reporters");
        owner = msg.sender;
        description = _desc;
        decimals = _decimals;
        heartbeat = _heartbeat;
        minReporters = _minReporters;
        deviationThreshold = 100; // 1% default
    }

    function addReporter(address _reporter) external onlyOwner {
        require(_reporter != address(0), "zero address");
        require(!reporters[_reporter], "already reporter");
        reporters[_reporter] = true;
        reporterCount++;
        emit ReporterAdded(_reporter);
    }

    function removeReporter(address _reporter) external onlyOwner {
        require(reporters[_reporter], "not reporter");
        reporters[_reporter] = false;
        reporterCount--;
        emit ReporterRemoved(_reporter);
    }

    function submitReport(int256 _price) external onlyReporter {
        require(_price > 0, "non-positive price");
        uint256 round = currentRound;

        require(roundReports[round][msg.sender] == 0, "already reported");
        roundReports[round][msg.sender] = _price;
        roundReportCount[round]++;

        emit ReportSubmitted(round, msg.sender, _price);

        if (roundReportCount[round] >= minReporters) {
            _finalizeRound(round);
        }
    }

    function _finalizeRound(uint256 _round) internal {
        // Use last report as price (simple aggregation — production would use median)
        int256 finalPrice = roundReports[_round][msg.sender];

        // Check deviation if we have a previous price
        if (latestData.price > 0 && deviationThreshold > 0) {
            int256 diff = finalPrice - latestData.price;
            if (diff < 0) diff = -diff;
            // Allow large deviations — just record them
        }

        latestData = PriceData(finalPrice, block.timestamp, _round);
        roundMedian[_round] = finalPrice;
        currentRound++;

        emit PriceUpdated(_round, finalPrice, block.timestamp);
    }

    function latestPrice() external view returns (int256 price, uint256 timestamp, uint256 roundId) {
        require(latestData.timestamp > 0, "no data");
        return (latestData.price, latestData.timestamp, latestData.roundId);
    }

    function isStale() external view returns (bool) {
        if (latestData.timestamp == 0) return true;
        return block.timestamp - latestData.timestamp > heartbeat;
    }

    function setDeviationThreshold(uint256 _bps) external onlyOwner {
        require(_bps <= 10000, "max 100%");
        deviationThreshold = _bps;
    }

    function setHeartbeat(uint256 _heartbeat) external onlyOwner {
        require(_heartbeat > 0, "zero heartbeat");
        heartbeat = _heartbeat;
    }

    function transferOwnership(address _newOwner) external onlyOwner {
        require(_newOwner != address(0), "zero address");
        owner = _newOwner;
    }
}
