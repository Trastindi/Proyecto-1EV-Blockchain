# JoyfeGame

El juego tiene su propia moneda, el token JOY. Los jugadores la consiguen pagando ETH, 1 EYH equivale a 1000 JOYs, y la gastan en comprar ítems dentro del juego. 

## 1. Arquitectura general
1. El owner decide qué jugadores pueden jugar.
   - Owner  -> JoyfeGame.permitirJugador(jugador) -> Whitelist.permitir()
2. Cuando el jugador se registra se mira si puede entrar o no.
    - Jugador-> JoyfeGame.registrarse("neo") -> Whitelist.isBanned/isAllowed
3. Cuando el jugador compra (mintea) se le dan los JOYs correspondientes.
    - Jugador-> JoyfeGame.comprarJoy() + ETH -> Token.mint(jugador, ETH*1000)
4. El creador puede crear items nuevos o activar los ya creados.
    - Owner  -> JoyfeGame.crearItem(...)/setItemActivo(...)
5. Se comprueba que sea un Token valido mediante la una función heredada de OpenZeppelin.
    - Jugador-> Token.approve(JoyfeGame, precio)
6. El jugador puede comprar items con JOYs.
    - Jugador-> JoyfeGame.comprarItem(id) -> Token.transferFrom(jugador, owner, precio)
7. Todos los jugadores pueden ver su perfil y su inventario.
   - Cualquiera -> obtenerPerfil(addr) / obtenerInventario(addr)

## 2. JoyfeToken

### Qué hace
Es la moneda del juego, se obtiene usando ETH y sirve para comprar items en el juego.

### Quién puede mintear y por qué
Solo la dirección autorizada y el owner puede mintear.
Si lo intenta cualquier otra la operación será revertida.

### Funciones, errores y evento
1. Guardamos la dirección que puede mintear:
```solidity
address public minter;
```

2. En caso de que se inclupa la condición y alguien no autorizado o erroneo sale el error y se revierte el contrato:
```solidity
    error MinterNoAutorizado(address caller);

    error DireccionInvalida();
```

3. Se puede actualizar la dirección que se encarga de mintear, pero necesitas la dirección anterior y la nueva:
```solidity
    event MinterActualizado(address indexed anterior, address indexed nuevo);
```

4. Aquí verificamos que solo la dirección autorizada pueda mintear y en caso contrario lo revierte:
```solidity
    modifier onlyMinter() {
        if (msg.sender != minter) revert MinterNoAutorizado(msg.sender);
        _;
    }
```

5. Aquí se construye el contrato con el nombre del Token, el simbolo y estabelzco al que lo despliega como minter actualizado:
```solidity
    constructor() ERC20("Joyfe Token", "JOY") Ownable(msg.sender) {}
```

6. Aquí es la función encargada de actualizar la dirección autorizada de mintear:
```solidity
    function setMinter(address nuevoMinter) external onlyOwner {
        if (nuevoMinter == address(0)) revert DireccionInvalida();
        emit MinterActualizado(minter, nuevoMinter);
        minter = nuevoMinter;
    }
```

7. La fnción encargada de efectuar el minteo.
```solidity
    function mint(address to, uint256 cantidad) external onlyMinter {
        _mint(to, cantidad);
    }
```
## 3. JoyfeWhitelist

### Estados de una dirección (enum)
Cada dirección tiene un estado: sin registrar, permitida o baneada.

### Quién puede permitir, banear y desbanear
Permitir una dirección y banear una dirección solo pueden el owner o JoyfeGame.

### Por qué una baneada no puede volver a ser permitida
Una dirección baneada no puede volver a ser permitida salvo que el owner la desbanee explícitamente.

### Funciones de consulta
Las funciones de consulta públicas son isAllowed y isBannedaddress.

## 4. JoyfeGame

### Interfaces usadas (IJoyfeToken e IJoyfeWhitelist)
```solidity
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
```
### Structs (Jugador, Item y Ofertas) y datos guardados
```solidity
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

struct Oferta {
    address proponente;
    address destinatario;
    uint256 itemOfrecido;
    uint256 itemPedido;
    bool activa;
}
```
### Modificadores propios (onlyRegisteredPlayer) y por qué existen
```solidity
modifier onlyRegisteredPlayer() {
    if (whitelist.isBanned(msg.sender)) revert JugadorBaneado(msg.sender);
    if (!_jugadores[msg.sender].registrado) {
        revert JugadorNoRegistrado(msg.sender);
    }
    _;
}
```
Su existencia es para asegurarme que los jugadores no registrados o baneados no puedan interactuar con el juego.

### Permitir o banear jugadores
```solidity
function permitirJugador(address cuenta) external onlyOwner {
    whitelist.permitir(cuenta);
}
function banearJugador(address cuenta) external onlyOwner {
    whitelist.banear(cuenta);
}
```

### Registro con alias
```solidity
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
```

### Swap ETH → JOY
```solidity
function _swap(address jugador, uint256 eth) private {
    if (eth == 0) revert SinEth();
    uint256 joy = eth * TASA_CAMBIO;
    token.mint(jugador, joy);
    emit JoyComprado(jugador, eth, joy);
    _retirarSiUmbral();
}
```

### Catálogo de ítems
```solidity
function totalItems() external view returns (uint256) {
    return _items.length;
}
```

### Compra de ítems
```solidity
function comprarItem(uint256 id) external nonReentrant onlyRegisteredPlayer {
    if (id >= _items.length) revert ItemInexistente(id);
    Item storage item = _items[id];
    if (!item.activo) revert ItemInactivo(id);
    if (item.stock == 0) revert SinStock(id);
    
    item.stock -= 1;
    _jugadores[msg.sender].itemsComprados += 1;
    _inventarios[msg.sender].push(id);
    
    token.transferFrom(msg.sender, owner(), item.precio);
    emit ItemComprado(msg.sender, id, item.precio);
}
```

### Consultas de perfil e inventario
```solidity
function obtenerPerfil(address cuenta) external view returns (Jugador memory) {
    return _jugadores[cuenta];
}

function obtenerInventario(address cuenta) external view returns (uint256[] memory) {
    return _inventarios[cuenta];
}
```

### Errores personalizados y eventos
```solidity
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

error ItemNoPoseido(address jugador, uint256 id);

error OfertaInexistente(uint256 id);

error OfertaNoActiva(uint256 id);

error NoEsDestinatario(address caller);

error NoEsParteDeLaOferta(address caller);

error IntercambioConUnoMismo();
```

## 5. Retirada automática de ETH
```solidity
function _retirarSiUmbral() private {
        uint256 saldo = address(this).balance;
        if (saldo >= umbralRetirada) {
            (bool ok, ) = payable(owner()).call{value: saldo}("");
            if (!ok) revert RetiradaFallida();
            emit FondosRetirados(owner(), saldo);
        }
    }
```

Tras comprar un item se llama a la función swap, la cual como ultima línea llama a retirarUmbral, si el umbral se cumple se paga autoamticamente al dueño del contrato, en caso de que no el swap continua, pero si falla el error revierte el intento de compra.

### Umbral
```solidity
uint256 public constant TASA_CAMBIO = 1000;
```
Se pasa en el constructor para estar seguro que no se puede cambiar desde fuera, en caso de querer cambiarlo será necesario relanzar el contrato.

## 6. Funcionalidad libre
```solidity
function proponerIntercambio(address destinatario, uint256 itemOfrecido, uint256 itemPedido)
    external
    onlyRegisteredPlayer
    returns (uint256 id)
{
    if (destinatario == msg.sender) revert IntercambioConUnoMismo();
    if (whitelist.isBanned(destinatario)) revert JugadorBaneado(destinatario);
    if (!_jugadores[destinatario].registrado) revert JugadorNoRegistrado(destinatario);
    if (!_poseeItem(msg.sender, itemOfrecido)) revert ItemNoPoseido(msg.sender, itemOfrecido);
    if (!_poseeItem(destinatario, itemPedido)) revert ItemNoPoseido(destinatario, itemPedido);
    id = _ofertas.length;
    _ofertas.push(Oferta(msg.sender, destinatario, itemOfrecido, itemPedido, true));
    emit IntercambioPropuesto(id, msg.sender, destinatario, itemOfrecido, itemPedido);
}

function aceptarIntercambio(uint256 id) external onlyRegisteredPlayer {
    if (id >= _ofertas.length) revert OfertaInexistente(id);
    Oferta storage oferta = _ofertas[id];
    if (!oferta.activa) revert OfertaNoActiva(id);
    if (msg.sender != oferta.destinatario) revert NoEsDestinatario(msg.sender);
    if (whitelist.isBanned(oferta.proponente)) revert JugadorBaneado(oferta.proponente);
    // Se vuelve a comprobar la propiedad: los ítems pudieron cambiar de dueño.
    if (!_poseeItem(oferta.proponente, oferta.itemOfrecido)) {
        revert ItemNoPoseido(oferta.proponente, oferta.itemOfrecido);
    }
    if (!_poseeItem(msg.sender, oferta.itemPedido)) {
        revert ItemNoPoseido(msg.sender, oferta.itemPedido);
    }
    oferta.activa = false;
    _quitarItem(oferta.proponente, oferta.itemOfrecido);
    _quitarItem(msg.sender, oferta.itemPedido);
    _inventarios[oferta.proponente].push(oferta.itemPedido);
    _inventarios[msg.sender].push(oferta.itemOfrecido);
    emit IntercambioAceptado(id);
}

function cancelarIntercambio(uint256 id) external {
    if (id >= _ofertas.length) revert OfertaInexistente(id);
    Oferta storage oferta = _ofertas[id];
    if (!oferta.activa) revert OfertaNoActiva(id);
    if (msg.sender != oferta.proponente && msg.sender != oferta.destinatario) {
        revert NoEsParteDeLaOferta(msg.sender);
    }
    oferta.activa = false;
    emit IntercambioCancelado(id);
}

function obtenerOferta(uint256 id) external view returns (Oferta memory) {
    if (id >= _ofertas.length) revert OfertaInexistente(id);
    return _ofertas[id];
}

function totalOfertas() external view returns (uint256) {
    return _ofertas.length;
}

function _poseeItem(address jugador, uint256 id) private view returns (bool) {
    uint256[] storage inv = _inventarios[jugador];
    for (uint256 i = 0; i < inv.length; i++) {
        if (inv[i] == id) return true;
    }
    return false;
}

function _quitarItem(address jugador, uint256 id) private {
    uint256[] storage inv = _inventarios[jugador];
    for (uint256 i = 0; i < inv.length; i++) {
        if (inv[i] == id) {
            inv[i] = inv[inv.length - 1];
            inv.pop();
            return;
        }
    }
}
```

Las funciones son para intercambiar objetos entre jugadores, el jugador interesado propone la oferta con el item que ofrece y el que pide.
La gente puede aceptar las ofertas o rechazarlas, se debe comprobar que la oferta sea a un jugador diferente al que la propone y que tanto el objeto a dar como a recibir esten en posesión de los respectivos jugadores.

## 7. Despliegue
<!-- Orden de despliegue, red Sepolia, setMinter y setGame, remitir a DATOS.md para las addresses. -->


## 8. Flujo de uso completo

<!-- Paso a paso: permitir, registrarse, comprar JOY, approve, comprar ítem, retirada. -->

## 9. Resumen de funciones y permisos

<!-- Tabla: contrato, función, quién puede llamarla. -->

## 10. Decisiones y limitaciones

<!-- Por qué elegiste este diseño, qué mejorarías, y recuerda que no hay datos personales on-chain. -->