// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract JoyfeWhitelist is Ownable {

    enum Estado {
        SinRegistrar,
        Permitida,
        Baneada
    }

    address public game;

    mapping(address => Estado) private _estados;

    error NoAutorizado(address caller);

    error DireccionBaneada(address cuenta);

    error NoEstaBaneada(address cuenta);

    error DireccionInvalida();

    event EstadoCambiado(address indexed cuenta, Estado estado);

    event GameActualizado(address indexed nuevoGame);

    modifier onlyOwnerOrGame() {
        if (msg.sender != owner() && msg.sender != game) {
            revert NoAutorizado(msg.sender);
        }
        _;
    }

    constructor() Ownable(msg.sender) {}

    function setGame(address nuevoGame) external onlyOwner {
        if (nuevoGame == address(0)) revert DireccionInvalida();
        game = nuevoGame;
        emit GameActualizado(nuevoGame);
    }

    function permitir(address cuenta) external onlyOwnerOrGame {
        if (_estados[cuenta] == Estado.Baneada) revert DireccionBaneada(cuenta);
        _estados[cuenta] = Estado.Permitida;
        emit EstadoCambiado(cuenta, Estado.Permitida);
    }

    function banear(address cuenta) external onlyOwnerOrGame {
        _estados[cuenta] = Estado.Baneada;
        emit EstadoCambiado(cuenta, Estado.Baneada);
    }

    function desbanear(address cuenta) external onlyOwner {
        if (_estados[cuenta] != Estado.Baneada) revert NoEstaBaneada(cuenta);
        _estados[cuenta] = Estado.SinRegistrar;
        emit EstadoCambiado(cuenta, Estado.SinRegistrar);
    }

    function isAllowed(address cuenta) external view returns (bool) {
        return _estados[cuenta] == Estado.Permitida;
    }

    function isBanned(address cuenta) external view returns (bool) {
        return _estados[cuenta] == Estado.Baneada;
    }

    function estadoDe(address cuenta) external view returns (Estado) {
        return _estados[cuenta];
    }
}