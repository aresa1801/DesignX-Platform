// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Burnable.sol";
import "@openzeppelin/contracts/token/common/ERC2981.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract DesignXNFT721 is ERC721URIStorage, ERC721Burnable, ERC2981, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public nextTokenId;
    uint256 public mintingFee;
    IERC20 public immutable paymentToken;
    address public immutable feeCollector;
    string private baseMetadataURI;

    uint96 public constant MAX_ROYALTY = 1000; // Maksimum 10%

    event Minted(address indexed to, uint256 indexed tokenId, string tokenURI);
    event MintingFeeUpdated(uint256 newFee);

    error MintFeeTransferFailed();
    error RoyaltyTooHigh();
    error InvalidTokenURI();

    constructor(
        string memory name_,
        string memory symbol_,
        string memory baseURI_,
        address paymentToken_,
        address feeCollector_,
        address initialOwner
    ) ERC721(name_, symbol_) Ownable(initialOwner) {
        require(paymentToken_ != address(0), "Invalid token address");
        require(feeCollector_ != address(0), "Invalid fee wallet");

        baseMetadataURI = baseURI_;
        paymentToken = IERC20(paymentToken_);
        feeCollector = feeCollector_;
        mintingFee = 5000 * 10 ** 2; // 5000 IDRT (2 decimal IDRT)
    }

    modifier validRoyalty(uint96 royaltyFee) {
        if (royaltyFee > MAX_ROYALTY) revert RoyaltyTooHigh();
        _;
    }

    function mint(string memory tokenPath, uint96 royaltyFee)
        external
        nonReentrant
        validRoyalty(royaltyFee)
        returns (uint256 tokenId)
    {
        if (bytes(tokenPath).length == 0) revert InvalidTokenURI();

        paymentToken.safeTransferFrom(msg.sender, feeCollector, mintingFee);

        tokenId = nextTokenId;
        unchecked { nextTokenId++; }

        _safeMint(msg.sender, tokenId);
        string memory fullURI = string(abi.encodePacked(baseMetadataURI, tokenPath));
        _setTokenURI(tokenId, fullURI);
        _setTokenRoyalty(tokenId, msg.sender, royaltyFee);

        emit Minted(msg.sender, tokenId, fullURI);
        return tokenId;
    }

    function updateMintingFee(uint256 newFee) external onlyOwner {
        mintingFee = newFee;
        emit MintingFeeUpdated(newFee);
    }

    function _baseURI() internal view override returns (string memory) {
        return baseMetadataURI;
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, ERC2981)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
