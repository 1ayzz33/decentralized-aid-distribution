// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title AidDistribution
 * @dev Decentralized application for transparent distribution of
 *      palliative/government aid. All allocations and claims are
 *      recorded on-chain for full auditability.
 */
contract AidDistribution {
    address public owner;
    uint256 public constant AID_CLAIM_DEADLINE_DAYS = 90;

    // ---------- Data structures ----------

    struct Beneficiary {
        address addr;
        string name;
        string bvn;           // Bank Verification Number (Nigeria)
        string phone;
        string location;
        bool isRegistered;
        bool isActive;
        uint256 registeredAt;
    }

    struct AidAllocation {
        uint256 id;
        address beneficiary;
        string aidType;       // e.g. "Food", "Cash", "Medical"
        uint256 amount;       // amount in kobo / smallest currency unit
        bool isClaimed;
        uint256 allocatedAt;
        uint256 claimedAt;
    }

    // ---------- State ----------

    mapping(address => Beneficiary) public beneficiaries;
    mapping(uint256 => AidAllocation) public aidAllocations;
    mapping(address => uint256[]) public beneficiaryAidIds;

    uint256 public aidCounter;
    uint256 public totalAidAllocated;
    uint256 public totalBeneficiaryCount;
    uint256 public totalAidClaimed;

    // ---------- Events ----------

    event BeneficiaryRegistered(
        address indexed beneficiary,
        string name,
        string bvn,
        string location,
        uint256 timestamp
    );

    event AidAllocated(
        uint256 indexed aidId,
        address indexed beneficiary,
        string aidType,
        uint256 amount,
        uint256 timestamp
    );

    event AidClaimed(
        uint256 indexed aidId,
        address indexed beneficiary,
        uint256 amount,
        uint256 timestamp
    );

    event AdminUpdated(address indexed newAdmin);

    // ---------- Modifiers ----------

    modifier onlyOwner() {
        require(msg.sender == owner, "AidDistribution: caller is not the owner");
        _;
    }

    modifier beneficiaryExists(address beneficiary) {
        require(beneficiaries[beneficiary].isRegistered, "AidDistribution: beneficiary not registered");
        _;
    }

    modifier beneficiaryIsActive(address beneficiary) {
        require(beneficiaries[beneficiary].isActive, "AidDistribution: beneficiary is not active");
        _;
    }

    // ---------- Constructor ----------

    constructor() {
        owner = msg.sender;
        emit AdminUpdated(owner);
    }

    // ---------- Owner functions ----------

    /**
     * @dev Transfer ownership to a new admin address.
     */
    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "AidDistribution: invalid new owner");
        owner = newOwner;
        emit AdminUpdated(newOwner);
    }

    /**
     * @dev Register a new beneficiary. Only callable by the owner.
     */
    function registerBeneficiary(
        address beneficiary,
        string memory name,
        string memory bvn,
        string memory phone,
        string memory location
    ) public onlyOwner {
        require(beneficiary != address(0), "AidDistribution: invalid beneficiary address");
        require(!beneficiaries[beneficiary].isRegistered, "AidDistribution: beneficiary already registered");
        require(bytes(name).length > 0, "AidDistribution: name is required");
        require(bytes(bvn).length > 0, "AidDistribution: BVN is required");

        beneficiaries[beneficiary] = Beneficiary({
            addr: beneficiary,
            name: name,
            bvn: bvn,
            phone: phone,
            location: location,
            isRegistered: true,
            isActive: true,
            registeredAt: block.timestamp
        });

        totalBeneficiaryCount += 1;

        emit BeneficiaryRegistered(beneficiary, name, bvn, location, block.timestamp);
    }

    /**
     * @dev Deactivate or reactivate a beneficiary. Only callable by the owner.
     */
    function setBeneficiaryStatus(address beneficiary, bool isActive) public onlyOwner {
        require(beneficiaries[beneficiary].isRegistered, "AidDistribution: beneficiary not registered");
        beneficiaries[beneficiary].isActive = isActive;
    }

    /**
     * @dev Allocate aid to a registered beneficiary. Only callable by the owner.
     */
    function allocateAid(
        address beneficiary,
        string memory aidType,
        uint256 amount
    ) public onlyOwner beneficiaryExists(beneficiary) beneficiaryIsActive(beneficiary) {
        require(bytes(aidType).length > 0, "AidDistribution: aid type is required");
        require(amount > 0, "AidDistribution: amount must be greater than zero");

        aidCounter++;
        aidAllocations[aidCounter] = AidAllocation({
            id: aidCounter,
            beneficiary: beneficiary,
            aidType: aidType,
            amount: amount,
            isClaimed: false,
            allocatedAt: block.timestamp,
            claimedAt: 0
        });

        beneficiaryAidIds[beneficiary].push(aidCounter);
        totalAidAllocated += amount;

        emit AidAllocated(aidCounter, beneficiary, aidType, amount, block.timestamp);
    }

    // ---------- Beneficiary functions ----------

    /**
     * @dev Claim allocated aid. Only callable by the beneficiary.
     */
    function claimAid(uint256 aidId) public {
        require(aidId > 0 && aidId <= aidCounter, "AidDistribution: invalid aid ID");
        AidAllocation storage allocation = aidAllocations[aidId];
        require(!allocation.isClaimed, "AidDistribution: aid already claimed");
        require(allocation.beneficiary == msg.sender, "AidDistribution: not your aid allocation");
        require(beneficiaries[msg.sender].isActive, "AidDistribution: beneficiary is not active");

        allocation.isClaimed = true;
        allocation.claimedAt = block.timestamp;
        totalAidClaimed += allocation.amount;

        emit AidClaimed(aidId, msg.sender, allocation.amount, block.timestamp);
    }

    // ---------- View functions ----------

    /**
     * @dev Get beneficiary details by address.
     */
    function getBeneficiary(address beneficiary) public view returns (
        address addr,
        string memory name,
        string memory bvn,
        string memory phone,
        string memory location,
        bool isRegistered,
        bool isActive,
        uint256 registeredAt
    ) {
        Beneficiary storage b = beneficiaries[beneficiary];
        return (
            b.addr,
            b.name,
            b.bvn,
            b.phone,
            b.location,
            b.isRegistered,
            b.isActive,
            b.registeredAt
        );
    }

    /**
     * @dev Get aid allocation details by ID.
     */
    function getAidAllocation(uint256 aidId) public view returns (
        uint256 id,
        address beneficiary,
        string memory aidType,
        uint256 amount,
        bool isClaimed,
        uint256 allocatedAt,
        uint256 claimedAt
    ) {
        AidAllocation storage a = aidAllocations[aidId];
        return (
            a.id,
            a.beneficiary,
            a.aidType,
            a.amount,
            a.isClaimed,
            a.allocatedAt,
            a.claimedAt
        );
    }

    /**
     * @dev Get all aid IDs allocated to a beneficiary.
     */
    function getBeneficiaryAidIds(address beneficiary) public view returns (uint256[] memory) {
        return beneficiaryAidIds[beneficiary];
    }

    /**
     * @dev Get total number of aid allocations.
     */
    function getAidCount() public view returns (uint256) {
        return aidCounter;
    }

    /**
     * @dev Get platform totals.
     */
    function getPlatformStats() public view returns (
        uint256 beneficiaries_,
        uint256 allocated_,
        uint256 claimed_,
        uint256 pending_
    ) {
        uint256 count = 0;
        for (uint256 i = 1; i <= aidCounter; i++) {
            if (!aidAllocations[i].isClaimed) {
                count += aidAllocations[i].amount;
            }
        }
        return (totalBeneficiaryCount, totalAidAllocated, totalAidClaimed, count);
    }

    /**
     * @dev Count registered beneficiaries.
     */
    function beneficiaryCount() public view returns (uint256) {
        return totalBeneficiaryCount;
    }

    /**
     * @dev Check if an address is the contract owner.
     */
    function isOwner() public view returns (bool) {
        return msg.sender == owner;
    }

    /**
     * @dev Receive Ether (optional, for future use).
     */
    receive() external payable {
        // Allow contract to receive native currency if needed
    }

    fallback() external payable {
        // Allow contract to receive native currency if needed
    }
}
