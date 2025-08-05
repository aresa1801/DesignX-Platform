// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

interface IDesignXNFT721 {
    function mint(string calldata tokenPath, uint96 royaltyFee) external returns (uint256 tokenId);
}

interface IDesignXNFT1155 {
    function mintBatch(uint256 amount, string calldata tokenPath, uint96 royaltyFee) external returns (uint256 tokenId);
}

contract DesignXMintRouter is Ownable, ReentrancyGuard {
    IDesignXNFT721 public immutable erc721Contract;
    IDesignXNFT1155 public immutable erc1155Contract;

    event ExclusiveMinted(address indexed user, uint256 indexed tokenId);
    event BatchMinted(address indexed user, uint256 indexed tokenId, uint256 amount);

    constructor(address _erc721, address _erc1155, address _owner) Ownable(_owner) {
        require(_erc721 != address(0), "Invalid ERC721 address");
        require(_erc1155 != address(0), "Invalid ERC1155 address");

        erc721Contract = IDesignXNFT721(_erc721);
        erc1155Contract = IDesignXNFT1155(_erc1155);
    }

    function mintExclusive(string calldata tokenPath, uint96 royaltyFee)
        external
        nonReentrant
        returns (uint256 tokenId)
    {
        tokenId = erc721Contract.mint(tokenPath, royaltyFee);
        emit ExclusiveMinted(msg.sender, tokenId);
    }

    function mintBatch(uint256 amount, string calldata tokenPath, uint96 royaltyFee)
        external
        nonReentrant
        returns (uint256 tokenId)
    {
        tokenId = erc1155Contract.mintBatch(amount, tokenPath, royaltyFee);
        emit BatchMinted(msg.sender, tokenId, amount);
    }
}
