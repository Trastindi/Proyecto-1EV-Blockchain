# JoyfeGame

<!-- Qué es el proyecto en 2-3 líneas: juego ficticio, token JOY, tres contratos, red Sepolia. -->

## 1. Arquitectura general

<!-- Qué hace cada contrato y cómo se comunican. Puedes añadir un esquema simple de quién llama a quién. -->

## 2. JoyfeToken

### Qué hace

### Quién puede mintear y por qué (F-1)

### Funciones, errores y evento

## 3. JoyfeWhitelist

### Estados de una dirección (enum)

### Quién puede permitir, banear y desbanear (F-2)

### Por qué una baneada no puede volver a ser permitida

### Funciones de consulta

## 4. JoyfeGame

### Interfaces usadas (IJoyfeToken e IJoyfeWhitelist)

### Structs (Jugador e Item) y datos guardados

### Modificadores propios (onlyRegisteredPlayer) y por qué existen

### Alta de jugadores y baneo (F-3)

### Registro con alias (F-4)

### Swap ETH → JOY (F-5)

### Catálogo de ítems (F-6)

### Compra de ítems y por qué hace falta approve (F-7)

### Consultas de perfil e inventario (F-8)

### Errores personalizados y eventos

## 5. Retirada automática de ETH (F-9)

<!-- En qué momento sabe el contrato que ha recibido ETH, qué hacen receive() y _swap, cómo funciona _retirarSiUmbral, por qué no hace falta ningún servicio externo, qué pasa si falla el envío. -->

### Umbral

<!-- 0,01 ETH en pruebas y 10 ETH en producción, y por qué se pasa en el constructor. -->

## 6. Funcionalidad libre (F-10)

<!-- Qué has añadido, por qué tiene sentido en el juego y cómo se usa. -->

## 7. Despliegue

<!-- Orden de despliegue, red Sepolia, setMinter y setGame, remitir a DATOS.md para las addresses. -->

## 8. Flujo de uso completo

<!-- Paso a paso: permitir, registrarse, comprar JOY, approve, comprar ítem, retirada. -->

## 9. Resumen de funciones y permisos

<!-- Tabla: contrato, función, quién puede llamarla. -->

## 10. Decisiones y limitaciones

<!-- Por qué elegiste este diseño, qué mejorarías, y recuerda que no hay datos personales on-chain. -->
