// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IJoyfeToken {
    function mint(address to, uint256 cantidad) external;
    function transferFrom(address from, address to, uint256 cantidad) external returns (bool);
}

interface IJoyfeWhitelist {
    function permitir(address cuenta) external;
    function banear(address cuenta) external;
    function isAllowed(address cuenta) external view returns (bool);
    function isBanned(address cuenta) external view returns (bool);
}

contract JoyfeGame is Ownable, ReentrancyGuard {
    
    struct Jugador {
        string nick;
        uint256 fechaAlta;
        uint256 itemsComprados;
        bool registrado;
    }

    struct Item {
        string nombre;
        uint256 precio;
        uint256 stock;
        bool activo;
    }

    uint256 public constant TASA_CAMBIO = 1000;

    IJoyfeToken public immutable token;

    IJoyfeWhitelist public immutable whitelist;

    uint256 public immutable umbralRetirada;

    mapping(address => Jugador) private _jugadores;

    Item[] private _items;

    mapping(address => uint256[]) private _inventarios;

    error JugadorBaneado(address jugador);

    error JugadorNoPermitido(address jugador);

    error JugadorNoRegistrado(address jugador);

    error YaRegistrado(address jugador);

    error NickVacio();

    error SinEth();

    error ItemInexistente(uint256 id);

    error ItemInactivo(uint256 id);

    error SinStock(uint256 id);

    error RetiradaFallida();

    event JugadorRecompensado(address indexed jugador, uint256 cantidad, string motivo);

    event JugadorRegistrado(address indexed jugador, string nick);

    event FondosRetirados(address indexed owner_, uint256 cantidad);

    event JoyComprado(address indexed jugador, uint256 eth, uint256 joy);

    event ItemCreado(uint256 indexed id, string nombre, uint256 precio, uint256 stock);

    event ItemActivado(uint256 indexed id, bool activo);

    event ItemComprado(address indexed jugador, uint256 indexed id, uint256 precio);

    modifier onlyRegisteredPlayer() {
        if (whitelist.isBanned(msg.sender)) revert JugadorBaneado(msg.sender);
        if (!_jugadores[msg.sender].registrado) {
            revert JugadorNoRegistrado(msg.sender);
        }
        _;
    }

    constructor(address token_, address whitelist_, uint256 umbral_) Ownable(msg.sender) {
        token = IJoyfeToken(token_);
        whitelist = IJoyfeWhitelist(whitelist_);
        umbralRetirada = umbral_;
    }

    receive() external payable nonReentrant onlyRegisteredPlayer {
        _swap(msg.sender, msg.value);
    }

    function permitirJugador(address cuenta) external onlyOwner {
        whitelist.permitir(cuenta);
    }

    function banearJugador(address cuenta) external onlyOwner {
        whitelist.banear(cuenta);
    }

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

    function comprarJoy() external payable nonReentrant onlyRegisteredPlayer {
        _swap(msg.sender, msg.value);
    }

    function recompensarJugador(address jugador, uint256 cantidad, string calldata motivo)
        external
        onlyOwner
    {
        if (!_jugadores[jugador].registrado) revert JugadorNoRegistrado(jugador);
        if (whitelist.isBanned(jugador)) revert JugadorBaneado(jugador);
        token.mint(jugador, cantidad);
        emit JugadorRecompensado(jugador, cantidad, motivo);
    }

    function crearItem(string calldata nombre, uint256 precio, uint256 stock)
        external
        onlyOwner
        returns (uint256 id)
    {
        id = _items.length;
        _items.push(Item(nombre, precio, stock, true));
        emit ItemCreado(id, nombre, precio, stock);
    }

    function setItemActivo(uint256 id, bool activo) external onlyOwner {
        if (id >= _items.length) revert ItemInexistente(id);
        _items[id].activo = activo;
        emit ItemActivado(id, activo);
    }

    function comprarItem(uint256 id) external nonReentrant onlyRegisteredPlayer {
        if (id >= _items.length) revert ItemInexistente(id);
        Item storage item = _items[id];
        if (!item.activo) revert ItemInactivo(id);
        if (item.stock == 0) revert SinStock(id);

        item.stock -= 1;
        _jugadores[msg.sender].itemsComprados += 1;
        _inventarios[msg.sender].push(id);

        // Mueve JOY del jugador al owner usando el allowance dado a este contrato.
        token.transferFrom(msg.sender, owner(), item.precio);
        emit ItemComprado(msg.sender, id, item.precio);
    }

    function obtenerPerfil(address cuenta) external view returns (Jugador memory) {
        return _jugadores[cuenta];
    }

    function obtenerInventario(address cuenta) external view returns (uint256[] memory) {
        return _inventarios[cuenta];
    }

    function obtenerItem(uint256 id) external view returns (Item memory) {
        if (id >= _items.length) revert ItemInexistente(id);
        return _items[id];
    }

    function totalItems() external view returns (uint256) {
        return _items.length;
    }

    function _swap(address jugador, uint256 eth) private {
        if (eth == 0) revert SinEth();
        uint256 joy = eth * TASA_CAMBIO;
        token.mint(jugador, joy);
        emit JoyComprado(jugador, eth, joy);
        _retirarSiUmbral();
    }

    function _retirarSiUmbral() private {
        uint256 saldo = address(this).balance;
        if (saldo >= umbralRetirada) {
            (bool ok, ) = payable(owner()).call{value: saldo}("");
            if (!ok) revert RetiradaFallida();
            emit FondosRetirados(owner(), saldo);
        }
    }
}