// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "@openzeppelin/contracts/utils/introspection/ERC165Checker.sol";
import "@openzeppelin/contracts/interfaces/IERC2981.sol";

contract DesignXMarketplace is Ownable, ReentrancyGuard, Pausable {
    using ERC165Checker for address;

    enum TokenStandard { ERC721, ERC1155 }

    struct Listing {
        address seller;
        address nftAddress;
        uint256 tokenId;
        uint256 quantity;
        uint256 price;
        TokenStandard standard;
        bool active;
    }

    IERC20 public immutable idrtToken;
    address public feeRecipient;
    uint96 public marketplaceFee = 250; // 2.5% (basis points)
    uint96 public constant MAX_MARKETPLACE_FEE = 1000; // 10%
    uint96 public constant MAX_ROYALTY = 2000; // 20%
    uint256 public constant MIN_PRICE = 1000; // Minimum 1000 IDRT

    address public immutable erc721Address;
    address public immutable erc1155Address;

    uint256 public listingCounter;
    mapping(uint256 => Listing) public listings;

    event Listed(
        uint256 indexed listingId,
        address indexed seller,
        address indexed nftAddress,
        uint256 tokenId,
        uint256 quantity,
        uint256 price,
        TokenStandard standard
    );

    event Purchase(
        uint256 indexed listingId,
        address indexed buyer,
        uint256 quantity
    );

    event ListingRemoved(uint256 indexed listingId);
    event FeeUpdated(uint96 newFee);
    event Paused();
    event Unpaused();

    constructor(
        address _idrtToken,
        address _feeRecipient,
        address _erc721,
        address _erc1155,
        address _initialOwner
    ) Ownable(_initialOwner) {
        require(_idrtToken != address(0), "Invalid IDRT address");
        require(_feeRecipient != address(0), "Invalid fee recipient");
        require(_erc721 != address(0), "Invalid ERC721");
        require(_erc1155 != address(0), "Invalid ERC1155");

        require(
            _erc721.supportsInterface(type(IERC721).interfaceId),
            "ERC721 interface not supported"
        );
        require(
            _erc1155.supportsInterface(type(IERC1155).interfaceId),
            "ERC1155 interface not supported"
        );

        idrtToken = IERC20(_idrtToken);
        feeRecipient = _feeRecipient;
        erc721Address = _erc721;
        erc1155Address = _erc1155;
    }

    function pause() external onlyOwner {
        _pause();
        emit Paused();
    }

    function unpause() external onlyOwner {
        _unpause();
        emit Unpaused();
    }

    function updateMarketplaceFee(uint96 newFee) external onlyOwner {
        require(newFee <= MAX_MARKETPLACE_FEE, "Fee too high");
        marketplaceFee = newFee;
        emit FeeUpdated(newFee);
    }

    function createListing(
        address nftAddress,
        uint256 tokenId,
        uint256 quantity,
        uint256 price,
        TokenStandard standard
    ) external whenNotPaused {
        require(price >= MIN_PRICE, "Price too low");
        require(
            nftAddress == erc721Address || nftAddress == erc1155Address,
            "NFT not authorized"
        );

        if (standard == TokenStandard.ERC721) {
            require(quantity == 1, "ERC721 only 1");
            require(
                IERC721(nftAddress).ownerOf(tokenId) == msg.sender,
                "Not owner"
            );
            require(
                IERC721(nftAddress).isApprovedForAll(msg.sender, address(this)) ||
                IERC721(nftAddress).getApproved(tokenId) == address(this),
                "Not approved"
            );
        } else {
            require(
                IERC1155(nftAddress).balanceOf(msg.sender, tokenId) >= quantity,
                "Insufficient balance"
            );
            require(
                IERC1155(nftAddress).isApprovedForAll(msg.sender, address(this)),
                "Not approved"
            );
        }

        listingCounter++;
        listings[listingCounter] = Listing({
            seller: msg.sender,
            nftAddress: nftAddress,
            tokenId: tokenId,
            quantity: quantity,
            price: price,
            standard: standard,
            active: true
        });

        emit Listed(listingCounter, msg.sender, nftAddress, tokenId, quantity, price, standard);
    }

    function cancelListing(uint256 listingId) external {
        Listing storage listing = listings[listingId];
        require(listing.active, "Inactive");
        require(listing.seller == msg.sender, "Not seller");
        listing.active = false;
        emit ListingRemoved(listingId);
    }

    function buy(uint256 listingId, uint256 quantity) external nonReentrant whenNotPaused {
        Listing storage listing = listings[listingId];
        require(listing.active, "Inactive");
        require(quantity > 0 && quantity <= listing.quantity, "Invalid qty");

        uint256 totalPrice = listing.price * quantity;
        require(
            idrtToken.transferFrom(msg.sender, address(this), totalPrice),
            "Payment failed"
        );

        // Royalty & Fee calculation
        (address royaltyReceiver, uint256 royaltyAmount) = IERC2981(listing.nftAddress).royaltyInfo(
            listing.tokenId,
            totalPrice
        );
        if (royaltyAmount > (totalPrice * MAX_ROYALTY) / 10000) {
            royaltyAmount = (totalPrice * MAX_ROYALTY) / 10000;
        }

        uint256 feeAmount = (totalPrice * marketplaceFee) / 10000;
        uint256 sellerAmount = totalPrice - feeAmount - royaltyAmount;

        require(idrtToken.transfer(listing.seller, sellerAmount), "Pay seller failed");
        if (feeAmount > 0) require(idrtToken.transfer(feeRecipient, feeAmount), "Pay fee failed");
        if (royaltyAmount > 0) require(idrtToken.transfer(royaltyReceiver, royaltyAmount), "Royalty failed");

        if (listing.standard == TokenStandard.ERC721) {
            require(
                IERC721(listing.nftAddress).ownerOf(listing.tokenId) == listing.seller,
                "Seller no longer owns"
            );
            IERC721(listing.nftAddress).safeTransferFrom(listing.seller, msg.sender, listing.tokenId);
            listing.active = false;
        } else {
            require(
                IERC1155(listing.nftAddress).balanceOf(listing.seller, listing.tokenId) >= quantity,
                "Seller insufficient"
            );
            IERC1155(listing.nftAddress).safeTransferFrom(
                listing.seller,
                msg.sender,
                listing.tokenId,
                quantity,
                ""
            );
            listing.quantity -= quantity;
            if (listing.quantity == 0) {
                listing.active = false;
            }
        }

        emit Purchase(listingId, msg.sender, quantity);
    }

    function withdrawERC20(address token) external onlyOwner {
        IERC20 t = IERC20(token);
        uint256 bal = t.balanceOf(address(this));
        require(t.transfer(msg.sender, bal), "Withdraw failed");
    }

    function getListing(uint256 id) external view returns (Listing memory) {
        return listings[id];
    }
}