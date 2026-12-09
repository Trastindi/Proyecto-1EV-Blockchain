// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @notice Funciones de JoyfeToken que usa JoyfeGame.
interface IJoyfeToken {
    function mint(address to, uint256 cantidad) external;
}

/// @notice Funciones de JoyfeWhitelist que usa JoyfeGame.
interface IJoyfeWhitelist {
    function permitir(address cuenta) external;
    function banear(address cuenta) external;
    function isAllowed(address cuenta) external view returns (bool);
    function isBanned(address cuenta) external view returns (bool);
}

/// @title JoyfeGame
/// @notice Punto de entrada del juego: alta de jugadores, swap ETH->JOY.
/// @dev Llama a JoyfeToken y JoyfeWhitelist, que deben autorizarlo.
contract JoyfeGame is Ownable, ReentrancyGuard {
    /// @notice Datos de un jugador (sin datos personales).
    struct Jugador {
        string nick;
        uint256 fechaAlta;
        uint256 itemsComprados;
        bool registrado;
    }

    /// @notice Tipo de cambio fijo: 1 ETH = 1000 JOY.
    uint256 public constant TASA_CAMBIO = 1000;

    /// @notice Contrato del token JOY.
    IJoyfeToken public immutable token;

    /// @notice Contrato de la whitelist.
    IJoyfeWhitelist public immutable whitelist;

    /// @dev Jugadores registrados por dirección.
    mapping(address => Jugador) private _jugadores;

    /// @notice Se lanza si el jugador está baneado.
    /// @param jugador Dirección baneada.
    error JugadorBaneado(address jugador);

    /// @notice Se lanza si el jugador no está permitido.
    /// @param jugador Dirección no permitida.
    error JugadorNoPermitido(address jugador);

    /// @notice Se lanza si el jugador no se ha registrado.
    /// @param jugador Dirección sin registrar.
    error JugadorNoRegistrado(address jugador);

    /// @notice Se lanza si el jugador ya se había registrado.
    /// @param jugador Dirección ya registrada.
    error YaRegistrado(address jugador);

    /// @notice Se lanza si el alias está vacío.
    error NickVacio();

    /// @notice Se lanza si se envía 0 ETH al swap.
    error SinEth();

    /// @notice Se emite al registrarse un jugador.
    /// @param jugador Dirección del jugador.
    /// @param nick Alias elegido.
    event JugadorRegistrado(address indexed jugador, string nick);

    /// @notice Se emite al cambiar ETH por JOY.
    /// @param jugador Dirección del jugador.
    /// @param eth ETH enviado (wei).
    /// @param joy JOY recibido.
    event JoyComprado(address indexed jugador, uint256 eth, uint256 joy);

    /// @dev Solo jugadores registrados y no baneados.
    modifier onlyRegisteredPlayer() {
        if (whitelist.isBanned(msg.sender)) revert JugadorBaneado(msg.sender);
        if (!_jugadores[msg.sender].registrado) {
            revert JugadorNoRegistrado(msg.sender);
        }
        _;
    }

    /// @notice Despliega JoyfeGame; el desplegador es el owner.
    /// @param token_ Dirección de JoyfeToken.
    /// @param whitelist_ Dirección de JoyfeWhitelist.
    constructor(address token_, address whitelist_) Ownable(msg.sender) {
        token = IJoyfeToken(token_);
        whitelist = IJoyfeWhitelist(whitelist_);
    }

    /// @notice [F-3] Da de alta a una dirección en la whitelist.
    /// @param cuenta Dirección a permitir.
    function permitirJugador(address cuenta) external onlyOwner {
        whitelist.permitir(cuenta);
    }

    /// @notice [F-3] Banea a una dirección en la whitelist.
    /// @param cuenta Dirección a banear.
    function banearJugador(address cuenta) external onlyOwner {
        whitelist.banear(cuenta);
    }

    /// @notice [F-4] El jugador permitido se registra con un alias.
    /// @param nick Alias (no usar datos personales).
    function registrarse(string calldata nick) external {
        if (whitelist.isBanned(msg.sender)) revert JugadorBaneado(msg.sender);
        if (!whitelist.isAllowed(msg.sender)) {
            revert JugadorNoPermitido(msg.sender);
        }
        if (_jugadores[msg.sender].registrado) revert YaRegistrado(msg.sender);
        if (bytes(nick).length == 0) revert NickVacio();

        _jugadores[msg.sender] = Jugador({
            nick: nick,
            fechaAlta: block.timestamp,
            itemsComprados: 0,
            registrado: true
        });
        emit JugadorRegistrado(msg.sender, nick);
    }

    /// @notice [F-5] Cambia el ETH enviado por JOY al tipo de cambio fijo.
    function comprarJoy() external payable nonReentrant onlyRegisteredPlayer {
        _swap(msg.sender, msg.value);
    }

    /// @dev Mintea JOY al jugador según el ETH recibido.
    function _swap(address jugador, uint256 eth) private {
        if (eth == 0) revert SinEth();
        uint256 joy = eth * TASA_CAMBIO;
        token.mint(jugador, joy);
        emit JoyComprado(jugador, eth, joy);
    }
}
