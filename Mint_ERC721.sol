// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Burnable.sol";
import "@openzeppelin/contracts/token/common/ERC2981.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract DesignXNFT721 is ERC721, ERC721Burnable, ERC2981, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public nextTokenId;
    uint256 public mintingFee;                // dalam smallest unit IDRT (umumnya 2 desimal)
    IERC20  public immutable paymentToken;    // IDRT (ERC-20)
    address public immutable feeCollector;    // wallet penerima minting fee
    string  private baseMetadataURI;          // ex: ipfs://<CID>/  atau https://gateway.pinata.cloud/ipfs/<CID>/

    // Simpan URI per token agar minim konflik inheritance
    mapping(uint256 => string) private _tokenURIs;

    uint96 public constant MAX_ROYALTY = 1000; // maks 10% (basis points)

    event Minted(address indexed to, uint256 indexed tokenId, string tokenURI);
    event MintingFeeUpdated(uint256 newFee);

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

        // Default 5000 IDRT (IDRT umumnya 2 desimal)
        mintingFee = 5000 * 10 ** 2;
    }

    modifier validRoyalty(uint96 royaltyFee) {
        if (royaltyFee > MAX_ROYALTY) revert RoyaltyTooHigh();
        _;
    }

    /**
     * @notice Mint satu NFT ERC-721
     * @param tokenPath path metadata relatif terhadap base URI, contoh: "QmHash/metadata.json" atau "collection/1.json"
     * @param royaltyFee fee royalty per-token (basis points), maks 10% (1000 bps)
     */
    function mint(string memory tokenPath, uint96 royaltyFee)
        external
        nonReentrant
        validRoyalty(royaltyFee)
        returns (uint256 tokenId)
    {
        if (bytes(tokenPath).length == 0) revert InvalidTokenURI();

        // Bayar minting fee ke feeCollector
        paymentToken.safeTransferFrom(msg.sender, feeCollector, mintingFee);

        // Mint token
        tokenId = nextTokenId;
        unchecked { nextTokenId++; }

        _safeMint(msg.sender, tokenId);

        // Set tokenURI = baseMetadataURI + tokenPath
        string memory fullURI = string(abi.encodePacked(baseMetadataURI, tokenPath));
        _tokenURIs[tokenId] = fullURI;

        // Set royalty per-token (receiver = minter/creator)
        _setTokenRoyalty(tokenId, msg.sender, royaltyFee);

        emit Minted(msg.sender, tokenId, fullURI);
        return tokenId;
    }

    function updateMintingFee(uint256 newFee) external onlyOwner {
        mintingFee = newFee;
        emit MintingFeeUpdated(newFee);
    }

    // ===== Views / Overrides =====

    // OpenZeppelin v5 tidak punya _exists(); gunakan _ownerOf(tokenId) != address(0)
    function tokenURI(uint256 tokenId)
        public
        view
        override
        returns (string memory)
    {
        require(_ownerOf(tokenId) != address(0), "URI query for nonexistent token");
        return _tokenURIs[tokenId];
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
