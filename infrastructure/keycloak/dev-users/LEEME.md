# Usuarios de prueba (solo desarrollo)

`nexuswst-users-0.json` crea en Keycloak siete usuarios ficticios (`@nexus.local`), uno por perfil. Solo los carga `docker-compose.override.yml`, es decir, el entorno de desarrollo. Producción no los importa.

**Contraseña:** todos usan el valor de ejemplo `Dev-CAMBIAR-0000`, que está en el campo `credentials[].value` del JSON.

**Cámbiala antes de levantar el proyecto** y nunca reutilices este valor fuera de tu equipo:

1. Reemplaza `Dev-CAMBIAR-0000` por tu propia contraseña en los siete usuarios del JSON. La política del realm exige al menos 8 caracteres, una mayúscula y un número, y que no sea igual al usuario.
2. Si Keycloak ya importó los usuarios, recrea su volumen (`docker compose down -v`) o cambia la contraseña desde la consola de administración.

Las pruebas E2E (`frontend-web/e2e/helpers.ts`) leen la contraseña desde este mismo JSON, así que no hay que cambiarla en otro lugar.
