// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title JoyfeWhitelist
/// @notice Registro de direcciones permitidas y baneadas de JoyfeGame.
/// @dev Pueden modificarlo el owner y el contrato JoyfeGame (`game`).
contract JoyfeWhitelist is Ownable {
    /// @notice Estado de una dirección en la whitelist.
    enum Estado {
        SinRegistrar,
        Permitida,
        Baneada
    }

    /// @notice Contrato JoyfeGame autorizado a modificar la whitelist.
    address public game;

    /// @dev Estado de cada dirección (por defecto SinRegistrar).
    mapping(address => Estado) private _estados;

    /// @notice Se lanza si quien llama no es el owner ni JoyfeGame.
    /// @param caller Dirección que ha intentado la operación.
    error NoAutorizado(address caller);

    /// @notice Se lanza al intentar permitir a una dirección baneada.
    /// @param cuenta Dirección baneada.
    error DireccionBaneada(address cuenta);

    /// @notice Se lanza al intentar desbanear a una dirección no baneada.
    /// @param cuenta Dirección afectada.
    error NoEstaBaneada(address cuenta);

    /// @notice Se lanza al usar la dirección cero.
    error DireccionInvalida();

    /// @notice Se emite cuando cambia el estado de una dirección.
    /// @param cuenta Dirección afectada.
    /// @param estado Nuevo estado.
    event EstadoCambiado(address indexed cuenta, Estado estado);

    /// @notice Se emite al cambiar el contrato JoyfeGame autorizado.
    /// @param nuevoGame Nueva dirección autorizada.
    event GameActualizado(address indexed nuevoGame);

    /// @dev Permite la llamada solo al owner o a JoyfeGame.
    modifier onlyOwnerOrGame() {
        if (msg.sender != owner() && msg.sender != game) {
            revert NoAutorizado(msg.sender);
        }
        _;
    }

    /// @notice El desplegador pasa a ser owner.
    constructor() Ownable(msg.sender) {}

    /// @notice Autoriza a JoyfeGame a modificar la whitelist.
    /// @param nuevoGame Dirección del contrato JoyfeGame.
    function setGame(address nuevoGame) external onlyOwner {
        if (nuevoGame == address(0)) revert DireccionInvalida();
        game = nuevoGame;
        emit GameActualizado(nuevoGame);
    }

    /// @notice Permite a una dirección. Una baneada no puede ser permitida.
    /// @param cuenta Dirección a permitir.
    function permitir(address cuenta) external onlyOwnerOrGame {
        if (_estados[cuenta] == Estado.Baneada) revert DireccionBaneada(cuenta);
        _estados[cuenta] = Estado.Permitida;
        emit EstadoCambiado(cuenta, Estado.Permitida);
    }

    /// @notice Banea a una dirección.
    /// @param cuenta Dirección a banear.
    function banear(address cuenta) external onlyOwnerOrGame {
        _estados[cuenta] = Estado.Baneada;
        emit EstadoCambiado(cuenta, Estado.Baneada);
    }

    /// @notice Quita el baneo; la dirección vuelve a SinRegistrar. Solo owner.
    /// @param cuenta Dirección a desbanear.
    function desbanear(address cuenta) external onlyOwner {
        if (_estados[cuenta] != Estado.Baneada) revert NoEstaBaneada(cuenta);
        _estados[cuenta] = Estado.SinRegistrar;
        emit EstadoCambiado(cuenta, Estado.SinRegistrar);
    }

    /// @notice Indica si una dirección está permitida.
    /// @param cuenta Dirección a consultar.
    /// @return true si su estado es Permitida.
    function isAllowed(address cuenta) external view returns (bool) {
        return _estados[cuenta] == Estado.Permitida;
    }

    /// @notice Indica si una dirección está baneada.
    /// @param cuenta Dirección a consultar.
    /// @return true si su estado es Baneada.
    function isBanned(address cuenta) external view returns (bool) {
        return _estados[cuenta] == Estado.Baneada;
    }

    /// @notice Devuelve el estado de una dirección.
    /// @param cuenta Dirección a consultar.
    /// @return Estado actual.
    function estadoDe(address cuenta) external view returns (Estado) {
        return _estados[cuenta];
    }
}
