// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title JoyfeToken
/// @notice Moneda del juego JoyfeGame (símbolo JOY, 18 decimales).
/// @dev Solo la dirección `minter` (el contrato JoyfeGame) puede emitir tokens.
contract JoyfeToken is ERC20, Ownable {
    /// @notice Dirección autorizada para mintear.
    address public minter;

    /// @notice Se lanza cuando alguien no autorizado intenta mintear.
    /// @param caller Dirección que ha intentado mintear.
    error MinterNoAutorizado(address caller);

    /// @notice Se lanza cuando se intenta usar la dirección cero como minter.
    error DireccionInvalida();

    /// @notice Se emite al cambiar la dirección autorizada para mintear.
    /// @param anterior Minter anterior.
    /// @param nuevo Minter nuevo.
    event MinterActualizado(address indexed anterior, address indexed nuevo);

    /// @dev Restringe la función a la dirección `minter`.
    modifier onlyMinter() {
        if (msg.sender != minter) revert MinterNoAutorizado(msg.sender);
        _;
    }

    /// @notice Crea el token JOY; el desplegador pasa a ser owner.
    constructor() ERC20("Joyfe Token", "JOY") Ownable(msg.sender) {}

    /// @notice Cambia la dirección autorizada para mintear.
    /// @param nuevoMinter Dirección de JoyfeGame (o la que corresponda).
    function setMinter(address nuevoMinter) external onlyOwner {
        if (nuevoMinter == address(0)) revert DireccionInvalida();
        emit MinterActualizado(minter, nuevoMinter);
        minter = nuevoMinter;
    }

    /// @notice Emite `cantidad` de JOY a `to`. Solo el minter autorizado.
    /// @param to Destinatario de los tokens.
    /// @param cantidad Cantidad en unidades mínimas (18 decimales).
    function mint(address to, uint256 cantidad) external onlyMinter {
        _mint(to, cantidad);
    }
}
