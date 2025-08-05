// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC721 {
    function ownerOf(uint256 tokenId) external view returns (address);
}

interface IERC1155 {
    function balanceOf(address account, uint256 id) external view returns (uint256);
}

contract NFTDownloadTracker {
    enum NFTStandard { ERC721, ERC1155 }

    struct DownloadConfig {
        bool enabled;
        bool oneTimeDownload;
    }

    struct DownloadStatus {
        bool downloaded;
        string fileType; // e.g., "image/png", "video/mp4", "application/pdf"
    }

    address public owner;

    // NFT contract => is allowed
    mapping(address => bool) public allowedNFTContracts;

    // NFT contract => config
    mapping(address => DownloadConfig) public downloadConfigs;

    // NFT contract => tokenId => user => status
    mapping(address => mapping(uint256 => mapping(address => DownloadStatus))) public downloadStatus;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event NFTContractAllowed(address nftContract, bool allowed);
    event DownloadMarked(address user, address nftContract, uint256 tokenId, string fileType);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier onlyAllowedNFT(address nftContract) {
        require(allowedNFTContracts[nftContract], "NFT contract not allowed");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Zero address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    function setAllowedNFTContract(address nftContract, bool allowed) external onlyOwner {
        require(nftContract != address(0), "Zero address");
        allowedNFTContracts[nftContract] = allowed;
        emit NFTContractAllowed(nftContract, allowed);
    }

    function setDownloadConfig(address nftContract, bool enabled, bool oneTime) external onlyOwner {
        require(nftContract != address(0), "Zero address");
        downloadConfigs[nftContract] = DownloadConfig(enabled, oneTime);
    }

    function markAsDownloaded(
        address nftContract,
        uint256 tokenId,
        NFTStandard standard,
        string calldata fileType
    ) external onlyAllowedNFT(nftContract) {
        require(downloadConfigs[nftContract].enabled, "Download not enabled");
        DownloadStatus storage status = downloadStatus[nftContract][tokenId][msg.sender];
        require(!status.downloaded || !downloadConfigs[nftContract].oneTimeDownload, "Already downloaded");

        // check ownership
        if (standard == NFTStandard.ERC721) {
            require(IERC721(nftContract).ownerOf(tokenId) == msg.sender, "Not token owner");
        } else {
            require(IERC1155(nftContract).balanceOf(msg.sender, tokenId) > 0, "No token balance");
        }

        downloadStatus[nftContract][tokenId][msg.sender] = DownloadStatus(true, fileType);
        emit DownloadMarked(msg.sender, nftContract, tokenId, fileType);
    }

    function hasDownloaded(
        address nftContract,
        uint256 tokenId,
        address user
    ) external view returns (bool downloaded, string memory fileType) {
        DownloadStatus storage status = downloadStatus[nftContract][tokenId][user];
        return (status.downloaded, status.fileType);
    }
}
