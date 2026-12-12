// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract JoyfeToken is ERC20, Ownable {
    address public minter;

    error MinterNoAutorizado(address caller);

    error DireccionInvalida();

    event MinterActualizado(address indexed anterior, address indexed nuevo);

    modifier onlyMinter() {
        if (msg.sender != minter) revert MinterNoAutorizado(msg.sender);
        _;
    }

    constructor() ERC20("Joyfe Token", "JOY") Ownable(msg.sender) {}

    function setMinter(address nuevoMinter) external onlyOwner {
        if (nuevoMinter == address(0)) revert DireccionInvalida();
        emit MinterActualizado(minter, nuevoMinter);
        minter = nuevoMinter;
    }

    function mint(address to, uint256 cantidad) external onlyMinter {
        _mint(to, cantidad);
    }
}