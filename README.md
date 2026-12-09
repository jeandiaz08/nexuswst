# NexusWST

**Plataforma web para coordinar las órdenes de salida de una empresa logística.**

Proyecto de título de Ingeniería en Informática, Duoc UC, 2026, desarrollado para un caso real: la empresa logística **WeStorage**.

![Go](https://img.shields.io/badge/Go-1.26-00ADD8?logo=go&logoColor=white)
![Next.js](https://img.shields.io/badge/Next.js-16-000000?logo=nextdotjs&logoColor=white)
![TypeScript](https://img.shields.io/badge/TypeScript-5-3178C6?logo=typescript&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)
![Redis](https://img.shields.io/badge/Redis-7-DC382D?logo=redis&logoColor=white)
![Keycloak](https://img.shields.io/badge/Keycloak-26-4D4D4D?logo=keycloak&logoColor=white)
![Docker](https://img.shields.io/badge/Docker_Compose-2496ED?logo=docker&logoColor=white)

> **Aviso.** Es un proyecto académico. Las integraciones con Invas (WMS), los canales de venta y los couriers funcionan con simuladores y con una API de prueba. El repositorio **no contiene datos reales del cliente**: empresas, usuarios y productos son ficticios.
>
> En el código, el dominio `@westorage.cl` identifica al **personal interno** del caso de estudio (por ejemplo, para separar los perfiles internos de los de clientes), y por eso aparece en la lógica de perfiles y en las pruebas.

## Equipo

| Integrante | Rol |
| --- | --- |
| **Jean Carlos Díaz Pérez** | Scrum Master y desarrollador |
| **Cristopher Lobos Martínez** | Product Owner y desarrollador |

## Funcionalidades principales

- **Recorrido completo de la orden:** ingreso desde los canales, validación, asignación a ola, preparación en bodega, empaque, despacho y entrega al courier, con historial de cada cambio de estado.
- **Perfiles por rol:** Administrador, Jefe de Operaciones, Empaque, Analista y Cliente. Cada perfil ve solo los menús y acciones que le corresponden, y el servidor aplica los mismos permisos.
- **Separación por empresa:** cada cliente ve únicamente sus órdenes, productos e integraciones; el personal interno puede trabajar con todas las empresas o filtrar por una.
- **Tiempo real:** los cambios de estado llegan a la pantalla por WebSocket (Redis Pub/Sub), sin recargar.
- **Integraciones:** recepción de órdenes por webhook y consulta periódica de canales (Shopify, Mercado Libre, WooCommerce, API propia), emisión de etiquetas con couriers y carga de órdenes en el WMS, todo con reintentos y registro de eventos.

## Arquitectura

| Componente | Tecnología | Responsabilidad |
| --- | --- | --- |
| **Frontend** | Next.js + TypeScript, BFF con Auth.js | Interfaz web. El navegador no maneja tokens: Next los guarda en una cookie cifrada y agrega el Bearer en el servidor (`/bff/...`). |
| **Core** | Go, monolito modular | Empresas, perfiles y permisos, productos, catálogos (caché Cache-Aside en Redis). |
| **Orders** | Go, arquitectura hexagonal (API + worker) | Órdenes y su máquina de estados, olas, despacho, integraciones y notificaciones. El worker procesa trabajos asíncronos desde Redis Streams. |
| **PostgreSQL 17** | — | Datos de Core y Orders (migraciones versionadas) y base de Keycloak. |
| **Redis 7** | — | Caché, cola de trabajos (Streams) y eventos en tiempo real (Pub/Sub). |
| **Keycloak** | OpenID Connect | Identidad, inicio de sesión con PKCE y tema propio. |
| **Traefik** | Proxy inverso | Enrutamiento, cabeceras de seguridad y HTTPS en producción. |

```mermaid
flowchart LR
    U([Navegador]) --> T[Traefik]
    T --> F["Frontend<br/>Next.js · BFF con Auth.js"]
    T --> K["Keycloak<br/>OIDC"]
    T -- WebSocket --> O
    F -- "/bff/core" --> C["Core · Go<br/>monolito modular"]
    F -- "/bff/orders" --> O["Orders · Go<br/>hexagonal: API + worker"]
    F -. inicio de sesión .-> K
    C --> P[("PostgreSQL 17")]
    O --> P
    C --> R[("Redis 7<br/>caché · Streams · Pub/Sub")]
    O --> R
    O -.-> X["Simuladores y API de prueba<br/>Invas · canales · couriers"]
```

Todo corre en contenedores con **Docker Compose**: un archivo base, un *override* de desarrollo (recarga en caliente, Mailpit, Adminer y datos ficticios) y uno de producción (HTTPS con Let's Encrypt).

## Calidad

| Verificación | Resultado |
| --- | --- |
| Plan de pruebas funcionales | **77/77** casos aprobados |
| Pruebas unitarias del frontend (Vitest) | **142/142** |
| Pruebas de Go Core | **59/59** |
| Pruebas de punta a punta | Playwright |
| Rendimiento (k6) | p95 de **64,97 ms** en prueba de estrés, sin errores |
| Seguridad | OWASP ZAP y `npm audit`: **0 vulnerabilidades** |
| Inspección de código | SonarQube |

La integración continua (GitHub Actions, [`.github/workflows/ci.yml`](.github/workflows/ci.yml)) revisa formato, `go vet` y pruebas con detector de carreras en ambos servicios Go; lint, tipos, pruebas y build del frontend; y construye las imágenes de producción. Los mismos pasos se pueden correr en local con `./scripts/ci.sh all`.

## Cómo levantarlo en desarrollo

**Requisitos:** Docker con Docker Compose v2. Opcional: `make`.

1. **Crea el archivo de variables** y cambia los valores marcados con `CAMBIAR` (para los secretos largos, `openssl rand -hex 32`):

   ```bash
   cp .env.example .env
   ```

2. **Define la contraseña de los usuarios de prueba.** Vienen con el valor de ejemplo `Dev-CAMBIAR-0000`; cámbialo antes de levantar el proyecto, como se explica en [`infrastructure/keycloak/dev-users/LEEME.md`](infrastructure/keycloak/dev-users/LEEME.md).

3. **Compila el tema de Keycloak** (solo necesita Docker):

   ```bash
   make theme
   # Sin make:
   docker run --rm -v "$PWD/infrastructure/keycloak/theme:/app" -w /app node:22-bookworm-slim sh docker-build.sh
   ```

4. **Levanta todo:**

   ```bash
   docker compose up -d --build
   ```

   La primera vez tarda varios minutos. `docker compose ps` debe mostrar `core`, `orders`, `postgres`, `redis` y `keycloak` como *healthy*.

5. **Entra a http://localhost** con uno de los usuarios de prueba (`admin@nexus.local`, `jefe@nexus.local`, `empaque@nexus.local`, `analista@nexus.local`, `cliente1@nexus.local`, …).

| URL | Qué es |
| --- | --- |
| http://localhost | Aplicación |
| http://localhost/api/core/ready | Estado de Core, PostgreSQL y Redis |
| http://127.0.0.1:8025 | Mailpit: correos de prueba |
| http://127.0.0.1:8089 | Adminer: cliente web de PostgreSQL |

La referencia de la API está en [`docs/API.md`](docs/API.md).

### Pruebas

```bash
# Go (cada servicio)
cd backend-core && go test ./...
cd orders-service && go test ./...

# Frontend: lint, tipos y pruebas unitarias (Vitest)
cd frontend-web && npm ci && npm run lint && npm run typecheck && npm test
```

**Pruebas de punta a punta (Playwright).** Corren contra el stack de desarrollo levantado (`docker compose up -d`) y usan el Chrome instalado en tu equipo:

```bash
cd frontend-web
npm ci
npm run test:e2e
```

Antes de cada corrida, `e2e/global-setup.ts` recarga el seed de desarrollo y el seed de demostración [`frontend-web/e2e/seed/seed_demo.sql`](frontend-web/e2e/seed/seed_demo.sql), con datos ficticios (empresas, órdenes en todos los estados, cortes, manifiestos), para que cada corrida parta del mismo estado. Las pruebas modifican esos datos, así que conviene correrlas en un entorno de desarrollo. Variables útiles: `E2E_SKIP_SEED=1` (no recarga el seed), `E2E_BASE` (URL de la aplicación, por defecto `http://localhost`) y `E2E_CHANNEL` (navegador de Playwright, por defecto `chrome`).

Hay 2 pruebas E2E con fallas conocidas (`integraciones.spec:29` y `retiro.spec:111`) y una condición de carrera en el primer inicio de sesión sobre una base recién creada; están identificadas para una mejora futura.

## Estructura

```
├── frontend-web/       Next.js: app, componentes, features, servicios; pruebas Vitest y Playwright
├── backend-core/       Go, monolito modular: módulos por dominio y migraciones
├── orders-service/     Go, hexagonal: dominio, aplicación, puertos, adaptadores, workers y migraciones
├── infrastructure/     Traefik, PostgreSQL, Redis, Keycloak (realm, tema y usuarios de prueba), seed ficticio
├── scripts/            CI, respaldo y restauración, utilidades de Keycloak
├── docs/API.md         Referencia de la API
└── docker-compose*.yml Base, desarrollo, producción y Cloudflare
```

## Pantallas

### Escritorio

**Inicio de sesión con el tema propio de NexusWST en Keycloak.**

![Pantalla de inicio de sesión de NexusWST con correo, contraseña y la opción de continuar con Microsoft](docs/screenshots/desktop/01-login.png)

**Validación del inicio de sesión cuando el correo o la contraseña no coinciden.**

![Inicio de sesión con el mensaje de error «El correo, usuario o contraseña son incorrectos» y los campos marcados en rojo](docs/screenshots/desktop/02-login-error.png)

**Cola de empaque: órdenes preparadas listas para tomar, con filtro por courier.**

![Pantalla Empaque, pestaña Por empacar, con indicadores por estado y tarjetas de órdenes preparadas con su cliente y courier](docs/screenshots/desktop/03-empaque.png)

**«Mi empaque»: las órdenes que tomó el usuario de empaque.**

![Pestaña Mi empaque con las cinco órdenes en empaque del usuario, cada una con productos, unidades y bultos](docs/screenshots/desktop/04-mi-empaque.png)

**Orden abierta en empaque: verificación de productos por SKU, bultos y acciones.**

![Orden 48257769221 en empaque con el lector de SKU, el producto por verificar y el panel de envío y bultos](docs/screenshots/desktop/05-empaque-orden-abierta.png)

**Listado de todas las órdenes con indicadores por estado.**

![Listado de órdenes con indicadores de Pendiente, En preparación, En empaque, Lista para retiro e Incidencias, y la tabla de órdenes](docs/screenshots/desktop/06-ordenes.png)

**Órdenes filtradas por el estado «En empaque» desde su indicador.**

![Listado de órdenes con el indicador En empaque seleccionado y la tabla mostrando solo las cinco órdenes en empaque](docs/screenshots/desktop/07-ordenes-filtro-empaque.png)

**Detalle de una orden seleccionada en el panel lateral.**

![Listado de órdenes con la orden 20006 resaltada y su detalle a la derecha: estado, información adicional, último cambio de estado y líneas](docs/screenshots/desktop/08-orden-detalle.png)

**Historial de estados de una orden, desde su creación.**

![Ventana Historial de estados de la orden 30003 con la línea de tiempo Creada, En validación, Validada, Asignación a ola y En preparación](docs/screenshots/desktop/09-historial-estados.png)

**Retiro y entrega con Blue Express seleccionado: lectura de etiquetas y conteo de bultos.**

![Pantalla Retiro y entrega con el courier BlueExpress seleccionado, su lista de retiro y el conteo de bultos esperados y marcados](docs/screenshots/desktop/10-retiro-entrega-bluexpress.png)

**Solicitudes de perfiles de clientes, con su estado.**

![Administración de clientes, pestaña Solicitudes, con indicadores de pendientes, aprobadas y rechazadas y la tabla de solicitudes](docs/screenshots/desktop/11-solicitudes.png)

### Responsive

<table>
  <tr>
    <td align="center" valign="top">
      <strong>Inicio de sesión en el celular.</strong><br><br>
      <img src="docs/screenshots/mobile/01-login.png" width="300" alt="Inicio de sesión de NexusWST en un celular">
    </td>
    <td align="center" valign="top">
      <strong>Listado de órdenes en el celular.</strong><br><br>
      <img src="docs/screenshots/mobile/02-ordenes.png" width="300" alt="Listado de órdenes en un celular, con indicadores desplazables, buscador, acciones y la tabla de órdenes">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top">
      <strong>Empaque de una orden en la tablet.</strong><br><br>
      <img src="docs/screenshots/tablet/01-empaque-orden-abierta.png" width="400" alt="Orden abierta en empaque en una tablet, con el lector de SKU, el producto por verificar y el panel de envío y bultos">
    </td>
    <td align="center" valign="top">
      <strong>Historial de estados en la tablet.</strong><br><br>
      <img src="docs/screenshots/tablet/02-historial-estados.png" width="400" alt="Historial de estados de la orden 30003 en una tablet, sobre el detalle de la orden">
    </td>
  </tr>
</table>

Las pantallas muestran solo los datos ficticios del seed de demostración. Se generan con [`scripts/screenshots/`](scripts/screenshots/).
