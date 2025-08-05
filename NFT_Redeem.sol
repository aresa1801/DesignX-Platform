// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/interfaces/IERC2981.sol";

contract DesignXRedeemNFT is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum NFTStandard { ERC721, ERC1155 }

    IERC20 public immutable paymentToken;        // IDRT Token
    address public feeCollector;                 // Fee collector wallet
    uint256 public redeemFeeERC721;              // Redeem fee untuk ERC721
    uint256 public redeemFeeERC1155;             // Redeem fee untuk ERC1155

    uint96 public constant FEE_PERCENTAGE = 2000; // 20% (basis point) untuk fee collector (sisanya ke creator)
    uint96 public constant DENOMINATOR = 10000;   // Basis 10000 untuk pembagian

    event Redeemed(
        address indexed user,
        address indexed nftContract,
        uint256 indexed tokenId,
        NFTStandard standard,
        string fileType,
        uint256 redeemFee
    );

    event FeeUpdated(uint256 newFeeERC721, uint256 newFeeERC1155);
    event FeeCollectorUpdated(address newFeeCollector);

    constructor(
        address _paymentToken,
        address _feeCollector,
        uint256 _redeemFeeERC721,
        uint256 _redeemFeeERC1155,
        address _initialOwner
    ) Ownable(_initialOwner) {
        require(_paymentToken != address(0), "Invalid token");
        require(_feeCollector != address(0), "Invalid collector");

        paymentToken = IERC20(_paymentToken);
        feeCollector = _feeCollector;
        redeemFeeERC721 = _redeemFeeERC721;
        redeemFeeERC1155 = _redeemFeeERC1155;
    }

    /// @notice Redeem NFT untuk download file tanpa burn NFT
    function redeemNFT(
        address nftContract,
        uint256 tokenId,
        NFTStandard standard,
        string calldata fileType
    ) external nonReentrant {
        // Pastikan user adalah pemilik NFT
        if (standard == NFTStandard.ERC721) {
            require(IERC721(nftContract).ownerOf(tokenId) == msg.sender, "Not owner of ERC721");
        } else {
            require(IERC1155(nftContract).balanceOf(msg.sender, tokenId) > 0, "No balance for ERC1155");
        }

        // Tentukan fee redeem
        uint256 redeemFee = (standard == NFTStandard.ERC721) ? redeemFeeERC721 : redeemFeeERC1155;

        // Transfer IDRT dari user ke kontrak ini
        paymentToken.safeTransferFrom(msg.sender, address(this), redeemFee);

        // Ambil informasi royalty creator jika ada
        (address creator, ) = _getRoyaltyInfo(nftContract, tokenId, redeemFee);

        // Hitung pembagian fee: 20% feeCollector & 80% creator
        uint256 feePart = (redeemFee * FEE_PERCENTAGE) / DENOMINATOR;
        uint256 creatorPart = redeemFee - feePart;

        // Transfer fee ke feeCollector
        if (feePart > 0) {
            paymentToken.safeTransfer(feeCollector, feePart);
        }

        // Transfer bagian untuk creator
        if (creator != address(0) && creatorPart > 0) {
            paymentToken.safeTransfer(creator, creatorPart);
        } else {
            // Jika tidak ada royalty info, creatorPart dikirim ke owner kontrak
            paymentToken.safeTransfer(owner(), creatorPart);
        }

        emit Redeemed(msg.sender, nftContract, tokenId, standard, fileType, redeemFee);
        // Frontend/backend dapat memicu proses download file setelah event ini.
    }

    /// @notice Ambil info royalty dari kontrak NFT jika mendukung EIP-2981
    function _getRoyaltyInfo(
        address nftContract,
        uint256 tokenId,
        uint256 salePrice
    ) internal view returns (address, uint256) {
        try IERC2981(nftContract).royaltyInfo(tokenId, salePrice) returns (address receiver, uint256 amount) {
            return (receiver, amount);
        } catch {
            return (address(0), 0);
        }
    }

    /// @notice Update fee redeem (owner only)
    function updateRedeemFees(uint256 newFeeERC721, uint256 newFeeERC1155) external onlyOwner {
        redeemFeeERC721 = newFeeERC721;
        redeemFeeERC1155 = newFeeERC1155;
        emit FeeUpdated(newFeeERC721, newFeeERC1155);
    }

    /// @notice Update wallet fee collector
    function updateFeeCollector(address newCollector) external onlyOwner {
        require(newCollector != address(0), "Invalid address");
        feeCollector = newCollector;
        emit FeeCollectorUpdated(newCollector);
    }

    /// @notice Ambil token IDRT yang tersisa di kontrak
    function withdrawTokens(address to) external onlyOwner {
        uint256 balance = paymentToken.balanceOf(address(this));
        require(balance > 0, "No balance");
        paymentToken.safeTransfer(to, balance);
    }
}
