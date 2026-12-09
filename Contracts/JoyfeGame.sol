// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @notice Funciones de JoyfeToken que usa JoyfeGame.
interface IJoyfeToken {
    function mint(address to, uint256 cantidad) external;
    function transferFrom(address from, address to, uint256 cantidad) external returns (bool);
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

    /// @notice Objeto del catálogo de la tienda.
    struct Item {
        string nombre;
        uint256 precio;
        uint256 stock;
        bool activo;
    }

    /// @notice Tipo de cambio fijo: 1 ETH = 1000 JOY.
    uint256 public constant TASA_CAMBIO = 1000;

    /// @notice Contrato del token JOY.
    IJoyfeToken public immutable token;

    /// @notice Contrato de la whitelist.
    IJoyfeWhitelist public immutable whitelist;

    /// @notice Saldo (wei) a partir del cual el ETH pasa al owner.
    uint256 public immutable umbralRetirada;

    /// @dev Jugadores registrados por dirección.
    mapping(address => Jugador) private _jugadores;

    /// @dev Catálogo; el id de un ítem es su posición en el array.
    Item[] private _items;

    /// @dev Ids de los ítems que posee cada jugador (con repeticiones).
    mapping(address => uint256[]) private _inventarios;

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

    /// @notice Se lanza si el ítem no existe.
    /// @param id Id consultado.
    error ItemInexistente(uint256 id);

    /// @notice Se lanza si el ítem está desactivado.
    /// @param id Id del ítem.
    error ItemInactivo(uint256 id);

    /// @notice Se lanza si no queda stock del ítem.
    /// @param id Id del ítem.
    error SinStock(uint256 id);

    /// @notice Se lanza si falla el envío de ETH al owner.
    error RetiradaFallida();

    /// @notice Se emite al recompensar a un jugador con JOY.
    /// @param jugador Jugador recompensado.
    /// @param cantidad JOY entregados.
    /// @param motivo Motivo de la recompensa.
    event JugadorRecompensado(address indexed jugador, uint256 cantidad, string motivo);

    /// @notice Se emite al registrarse un jugador.
    /// @param jugador Dirección del jugador.
    /// @param nick Alias elegido.
    event JugadorRegistrado(address indexed jugador, string nick);

    /// @notice Se emite cuando el ETH acumulado se envía al owner.
    /// @param owner_ Receptor del ETH.
    /// @param cantidad ETH enviado (wei).
    event FondosRetirados(address indexed owner_, uint256 cantidad);

    /// @notice Se emite al cambiar ETH por JOY.
    /// @param jugador Dirección del jugador.
    /// @param eth ETH enviado (wei).
    /// @param joy JOY recibido.
    event JoyComprado(address indexed jugador, uint256 eth, uint256 joy);

    /// @notice Se emite al crear un ítem.
    /// @param id Id del ítem.
    /// @param nombre Nombre del ítem.
    /// @param precio Precio en JOY.
    /// @param stock Unidades disponibles.
    event ItemCreado(uint256 indexed id, string nombre, uint256 precio, uint256 stock);

    /// @notice Se emite al activar o desactivar un ítem.
    /// @param id Id del ítem.
    /// @param activo Nuevo estado.
    event ItemActivado(uint256 indexed id, bool activo);

    /// @notice Se emite al comprar un ítem.
    /// @param jugador Comprador.
    /// @param id Id del ítem.
    /// @param precio JOY pagados.
    event ItemComprado(address indexed jugador, uint256 indexed id, uint256 precio);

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
    /// @param umbral_ Umbral de retirada en wei (p. ej. 0.01 ether en testnet).
    constructor(address token_, address whitelist_, uint256 umbral_) Ownable(msg.sender) {
        token = IJoyfeToken(token_);
        whitelist = IJoyfeWhitelist(whitelist_);
        umbralRetirada = umbral_;
    }

    /// @notice [F-9] Enviar ETH directamente al contrato equivale a un swap.
    /// @dev receive() se ejecuta en el momento exacto en que llega el ETH,
    /// así el contrato puede comprobar el umbral sin scripts ni oráculos.
    receive() external payable nonReentrant onlyRegisteredPlayer {
        _swap(msg.sender, msg.value);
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

    /// @notice [F-10] El owner recompensa con JOY a un jugador registrado.
    /// @param jugador Jugador a recompensar.
    /// @param cantidad JOY a entregar (18 decimales).
    /// @param motivo Motivo (p. ej. "ganador del torneo").
    function recompensarJugador(address jugador, uint256 cantidad, string calldata motivo)
        external
        onlyOwner
    {
        if (!_jugadores[jugador].registrado) revert JugadorNoRegistrado(jugador);
        if (whitelist.isBanned(jugador)) revert JugadorBaneado(jugador);
        token.mint(jugador, cantidad);
        emit JugadorRecompensado(jugador, cantidad, motivo);
    }

    /// @notice [F-6] Crea un ítem en el catálogo (queda activo).
    /// @param nombre Nombre del ítem.
    /// @param precio Precio en JOY (18 decimales).
    /// @param stock Unidades disponibles.
    /// @return id Id del ítem creado.
    function crearItem(string calldata nombre, uint256 precio, uint256 stock)
        external
        onlyOwner
        returns (uint256 id)
    {
        id = _items.length;
        _items.push(Item(nombre, precio, stock, true));
        emit ItemCreado(id, nombre, precio, stock);
    }

    /// @notice [F-6] Activa o desactiva un ítem.
    /// @param id Id del ítem.
    /// @param activo true para activarlo, false para desactivarlo.
    function setItemActivo(uint256 id, bool activo) external onlyOwner {
        if (id >= _items.length) revert ItemInexistente(id);
        _items[id].activo = activo;
        emit ItemActivado(id, activo);
    }

    /// @notice [F-7] Compra un ítem pagando en JOY (requiere approve previo).
    /// @param id Id del ítem.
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

    /// @notice [F-8] Devuelve el perfil de un jugador.
    /// @param cuenta Dirección del jugador.
    /// @return Datos del jugador.
    function obtenerPerfil(address cuenta) external view returns (Jugador memory) {
        return _jugadores[cuenta];
    }

    /// @notice [F-8] Devuelve los ids de los ítems de un jugador.
    /// @param cuenta Dirección del jugador.
    /// @return Ids de ítems (con repeticiones si compró varias unidades).
    function obtenerInventario(address cuenta) external view returns (uint256[] memory) {
        return _inventarios[cuenta];
    }

    /// @notice Devuelve un ítem del catálogo.
    /// @param id Id del ítem.
    /// @return Datos del ítem.
    function obtenerItem(uint256 id) external view returns (Item memory) {
        if (id >= _items.length) revert ItemInexistente(id);
        return _items[id];
    }

    /// @notice Número de ítems creados en el catálogo.
    /// @return Cantidad de ítems.
    function totalItems() external view returns (uint256) {
        return _items.length;
    }

    /// @dev Mintea JOY al jugador según el ETH recibido.
    function _swap(address jugador, uint256 eth) private {
        if (eth == 0) revert SinEth();
        uint256 joy = eth * TASA_CAMBIO;
        token.mint(jugador, joy);
        emit JoyComprado(jugador, eth, joy);
        _retirarSiUmbral();
    }

    /// @dev [F-9] Si el saldo alcanza el umbral, envía todo el ETH al owner.
    function _retirarSiUmbral() private {
        uint256 saldo = address(this).balance;
        if (saldo >= umbralRetirada) {
            (bool ok, ) = payable(owner()).call{value: saldo}("");
            if (!ok) revert RetiradaFallida();
            emit FondosRetirados(owner(), saldo);
        }
    }
}
