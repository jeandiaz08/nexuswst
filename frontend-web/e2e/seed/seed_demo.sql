-- NexusWST · datos de demostración para las pruebas E2E (SOLO desarrollo local).
-- Todos los datos son FICTICIOS: empresas, personas, correos, teléfonos, RUT y direcciones son inventados.
-- Lo carga frontend-web/e2e/global-setup.ts después del seed de desarrollo (infrastructure/dev-seed).
-- Se puede correr varias veces: primero borra lo anterior marcado como SEED.
BEGIN;
-- Borra todo lo creado por seed_demo.sql (empresas con tax_id 'SEED-%' y Andes Outdoor, id 900001).
CREATE TEMP TABLE IF NOT EXISTS _seed_orders ON COMMIT DROP AS
  SELECT o.id FROM orders o JOIN companies c ON c.id = o.company_id WHERE (c.tax_id LIKE 'SEED-%' OR c.id = 900001)
  UNION SELECT id FROM orders WHERE external_ref LIKE 'REG-E2E-%' -- órdenes de la e2e del registro (empresa del Cliente 1)
  -- Las tres órdenes de demostración de la Empresa Demo Uno (cliente1).
  UNION SELECT o.id FROM orders o JOIN companies c ON c.id = o.company_id WHERE c.tax_id = '11.111.111-1' AND o.external_ref IN ('30001', '30002', '30003');
DELETE FROM manifest_scans WHERE manifest_id IN (SELECT id FROM manifests WHERE notes = 'SEED');
-- Escaneos de bultos del seed hechos en manifiestos de prueba (no marcados SEED).
DELETE FROM manifest_scans WHERE package_id IN (SELECT id FROM order_packages WHERE order_id IN (SELECT id FROM _seed_orders));
DELETE FROM manifest_lines WHERE manifest_id IN (SELECT id FROM manifests WHERE notes = 'SEED')
                              OR order_id IN (SELECT id FROM _seed_orders);
DELETE FROM manifests WHERE notes = 'SEED';
-- Manifiestos de prueba que quedaron sin órdenes ni escaneos.
DELETE FROM manifests m WHERE NOT EXISTS (SELECT 1 FROM manifest_lines l WHERE l.manifest_id = m.id)
                         AND NOT EXISTS (SELECT 1 FROM manifest_scans s WHERE s.manifest_id = m.id);
DELETE FROM order_documents WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM order_packages  WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM order_events    WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM order_items     WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM tracking_events WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM job_outbox      WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM notification_reads WHERE notification_id IN (SELECT id FROM notifications WHERE order_id IN (SELECT id FROM _seed_orders));
DELETE FROM notifications   WHERE order_id IN (SELECT id FROM _seed_orders);
DELETE FROM orders          WHERE id IN (SELECT id FROM _seed_orders);
DELETE FROM stock_committed WHERE company_id IN (SELECT id FROM companies WHERE (tax_id LIKE 'SEED-%' OR id = 900001));
-- Tarea 09: auditoría y composición de los productos del seed y de los que crean las e2e (SKU «E2E-…»).
DELETE FROM user_audit WHERE target_product_id IN (SELECT id FROM products
    WHERE company_id IN (SELECT id FROM companies WHERE (tax_id LIKE 'SEED-%' OR id = 900001)) OR sku LIKE 'E2E-%');
DELETE FROM kit_components WHERE kit_id IN (SELECT id FROM products WHERE sku LIKE 'E2E-%' OR company_id IN (SELECT id FROM companies WHERE (tax_id LIKE 'SEED-%' OR id = 900001)))
    OR component_id IN (SELECT id FROM products WHERE sku LIKE 'E2E-%');
DELETE FROM products        WHERE sku LIKE 'E2E-%';
DELETE FROM products        WHERE company_id IN (SELECT id FROM companies WHERE (tax_id LIKE 'SEED-%' OR id = 900001));
-- Clientes (Tarea 07): solicitudes y auditoría de las empresas demo y de las que crean las e2e
-- («E2E · …»), antes de borrarlas (las FK de profile_requests y user_audit lo exigen).
CREATE TEMP TABLE IF NOT EXISTS _seed_companies ON COMMIT DROP AS
  SELECT id FROM companies WHERE (tax_id LIKE 'SEED-%' OR id = 900001) OR name LIKE 'E2E · %';
-- Tarea 10: integraciones de las empresas demo y de las e2e (incluye Empresa Demo Uno y Dos, donde
-- las e2e crean conexiones: el backend no tiene borrado). Primero los trabajos y los avisos recibidos
-- (webhook_inbox) que apuntan a ellas.
CREATE TEMP TABLE IF NOT EXISTS _seed_integrations ON COMMIT DROP AS
  SELECT id FROM integrations WHERE company_id IN (SELECT id FROM _seed_companies)
     OR company_id IN (SELECT id FROM companies WHERE tax_id IN ('11.111.111-1', '22.222.222-2'));
DELETE FROM job_outbox WHERE type = 'process_webhook' AND id IN
  (SELECT 'process_webhook:' || w.id FROM webhook_inbox w WHERE w.integration_id IN (SELECT id FROM _seed_integrations));
DELETE FROM webhook_inbox WHERE integration_id IN (SELECT id FROM _seed_integrations);
DELETE FROM integrations WHERE id IN (SELECT id FROM _seed_integrations);
DELETE FROM user_audit WHERE target_company_id IN (SELECT id FROM _seed_companies)
   OR request_id IN (SELECT id FROM profile_requests WHERE company_id IN (SELECT id FROM _seed_companies));
DELETE FROM profile_requests WHERE company_id IN (SELECT id FROM _seed_companies);
-- Perfiles Cliente de esas empresas (los del seed y los que crean las e2e) y lo que apunta a ellos.
CREATE TEMP TABLE IF NOT EXISTS _seed_users ON COMMIT DROP AS
  SELECT DISTINCT uc.user_id AS id FROM user_companies uc JOIN users u ON u.id = uc.user_id
  WHERE u.role = 'cliente' AND uc.company_id IN (SELECT id FROM _seed_companies);
DELETE FROM user_audit WHERE actor_user_id IN (SELECT id FROM _seed_users) OR target_user_id IN (SELECT id FROM _seed_users);
DELETE FROM profile_requests WHERE requested_by IN (SELECT id FROM _seed_users) OR target_user_id IN (SELECT id FROM _seed_users)
   OR created_user_id IN (SELECT id FROM _seed_users) OR reviewed_by IN (SELECT id FROM _seed_users);
DELETE FROM user_companies WHERE user_id IN (SELECT id FROM _seed_users);
DELETE FROM users WHERE id IN (SELECT id FROM _seed_users);
-- Tarea 07: solicitudes de la Empresa Demo Uno (las del seed y las que crean las e2e) y sus perfiles
-- de prueba (@demouno.cl), con la auditoría que apunta a ellos.
CREATE TEMP TABLE IF NOT EXISTS _seed_requests ON COMMIT DROP AS
  SELECT pr.id FROM profile_requests pr JOIN companies c ON c.id = pr.company_id WHERE c.tax_id = '11.111.111-1';
CREATE TEMP TABLE IF NOT EXISTS _seed_demo_users ON COMMIT DROP AS
  SELECT id FROM users WHERE role = 'cliente' AND email::text LIKE '%@demouno.cl';
DELETE FROM user_audit WHERE request_id IN (SELECT id FROM _seed_requests)
   OR target_user_id IN (SELECT id FROM _seed_demo_users) OR actor_user_id IN (SELECT id FROM _seed_demo_users);
DELETE FROM profile_requests WHERE id IN (SELECT id FROM _seed_requests)
   OR target_user_id IN (SELECT id FROM _seed_demo_users) OR created_user_id IN (SELECT id FROM _seed_demo_users);
DELETE FROM user_companies WHERE user_id IN (SELECT id FROM _seed_demo_users);
DELETE FROM users WHERE id IN (SELECT id FROM _seed_demo_users);
-- Tarea 08: perfiles de WeStorage del seed (@seed.westorage.cl o usuario «seed.…») y los que crean
-- las e2e (@e2e.westorage.cl o usuario «e2e.…»), con lo que apunta a ellos.
-- Tarea 08 · Fase 2: solicitudes internas (en desarrollo solo las crean el seed y las e2e) y su auditoría.
DELETE FROM user_audit WHERE request_id IN (SELECT id FROM profile_requests WHERE scope = 'internal') AND target_user_id IS NULL;
UPDATE user_audit SET request_id = NULL WHERE request_id IN (SELECT id FROM profile_requests WHERE scope = 'internal');
DELETE FROM profile_requests WHERE scope = 'internal';
CREATE TEMP TABLE IF NOT EXISTS _seed_internal_users ON COMMIT DROP AS
  SELECT id FROM users WHERE role <> 'cliente' AND (email::text LIKE '%@seed.westorage.cl' OR email::text LIKE '%@e2e.westorage.cl'
    OR username::text LIKE 'seed.%' OR username::text LIKE 'e2e.%');
DELETE FROM user_audit WHERE target_user_id IN (SELECT id FROM _seed_internal_users) OR actor_user_id IN (SELECT id FROM _seed_internal_users);
DELETE FROM profile_requests WHERE target_user_id IN (SELECT id FROM _seed_internal_users) OR created_user_id IN (SELECT id FROM _seed_internal_users)
   OR requested_by IN (SELECT id FROM _seed_internal_users) OR reviewed_by IN (SELECT id FROM _seed_internal_users);
DELETE FROM user_companies WHERE user_id IN (SELECT id FROM _seed_internal_users);
DELETE FROM users WHERE id IN (SELECT id FROM _seed_internal_users);
DELETE FROM user_companies  WHERE company_id IN (SELECT id FROM _seed_companies);
DELETE FROM wave_rules      WHERE name LIKE 'SEED · %';
DELETE FROM companies       WHERE id IN (SELECT id FROM _seed_companies);
DELETE FROM user_notes      WHERE body IN ('Revisar órdenes con stock pendiente', 'Revisar integración WooCommerce',
                                       'Confirmar recepción en Bodega San Bernardo', 'Hablar con equipo de análisis por sugerencia en plataforma');
DROP TABLE IF EXISTS _seed_orders;

-- Courier Recíbelo (de los mockups). Queda en el catálogo; no se borra al recargar el seed.
INSERT INTO couriers (code, name, active) VALUES ('recibelo', 'Recíbelo', true) ON CONFLICT (code) DO NOTHING;

-- Cortes del día (los define el Jefe de Operaciones). Un corte puede tener varios couriers,
-- cada uno con su hora de llegada, y un courier puede estar en varios cortes.
-- Solo desarrollo: reinicia TODOS los cortes, también los editados a mano.
DELETE FROM cutoff_couriers;
DELETE FROM cutoffs;
WITH c AS (INSERT INTO cutoffs (name, cutoff_time, updated_by) VALUES (NULL, '08:00', 'seed') RETURNING id)
INSERT INTO cutoff_couriers (cutoff_id, courier, arrival_time) SELECT c.id, v.courier, v.arrival::time FROM c, (VALUES ('recibelo', '09:15')) AS v(courier, arrival);
WITH c AS (INSERT INTO cutoffs (name, cutoff_time, updated_by) VALUES (NULL, '10:00', 'seed') RETURNING id)
INSERT INTO cutoff_couriers (cutoff_id, courier, arrival_time) SELECT c.id, v.courier, v.arrival::time FROM c, (VALUES ('recibelo', '10:15'), ('mercadoenvios', '10:15')) AS v(courier, arrival);
WITH c AS (INSERT INTO cutoffs (name, cutoff_time, updated_by) VALUES (NULL, '11:00', 'seed') RETURNING id)
INSERT INTO cutoff_couriers (cutoff_id, courier, arrival_time) SELECT c.id, v.courier, v.arrival::time FROM c, (VALUES ('blueexpress', '11:15'), ('starken', '11:30')) AS v(courier, arrival);
INSERT INTO ops_settings (key, value, updated_by) VALUES ('assignment_deadline', '12:00', 'seed') ON CONFLICT (key) DO UPDATE SET value = '12:00', updated_by = 'seed', updated_at = now();

-- Empresas y productos demo
-- Andes Outdoor es la empresa principal de la demo: nombre ficticio y RUT inventado con dígito verificador válido,
-- sin «(demo)» ni «SEED-».
-- Por eso lleva un id fijo (900001): la limpieza de este seed y borrar_seed_demo.sql la reconocen por
-- ese id, aunque se le cambie el nombre o el RUT. Las demás empresas demo siguen con RUT «SEED-…».
INSERT INTO companies (id, name, tax_id, wms_code, active, email, phone) VALUES (900001, 'Andes Outdoor SpA', '76.100.001-2', 'W001', true, 'contacto@andesoutdoor.cl', '+56 9 1234 5678');
INSERT INTO companies (name, tax_id, wms_code, active, email, phone) VALUES ('Casa Bella Ltda (demo)', 'SEED-76.100.002-2', 'W002', true, 'ventas@casabella.cl', '+56 2 2345 6789');
INSERT INTO companies (name, tax_id, wms_code, active, email) VALUES ('TecnoPlus SpA (demo)', 'SEED-76.100.003-3', 'W003', true, 'soporte@tecnoplus.cl');
-- Tarea 07: empresa inactiva, sin órdenes, con ola fija (las demás quedan en «General (según reglas)»
-- para no cambiar la asignación de las órdenes demo).
INSERT INTO companies (name, tax_id, wms_code, active, email, phone, wave_code) VALUES ('Montaña Sur SpA (demo)', 'SEED-76.100.004-4', 'W004', false, 'hola@montanasur.cl', '+56 9 8765 4321', 'PM');
-- Tarea 10: conexiones de demostración, 2 o 3 por proveedor que acepta el backend, alguna inactiva.
-- El secreto NO es válido (solo se puede cifrar con INTEGRATIONS_KEY, desde el backend): sirven para
-- mostrar la pantalla; para recibir webhooks de verdad hay que «Rotar secreto» en la conexión.
INSERT INTO integrations (company_id, provider, kind, channel, default_courier, secret_enc, active, created_by, created_at, updated_at)
SELECT c.id, v.provider, v.kind, v.provider, v.default_courier, 'SEED-sin-secreto-valido', v.active, 'user:1 Admin Demo',
       now() - v.age::interval, now() - v.age::interval
FROM (VALUES
  ('76.100.001-2', 'mercadolibre', 'channel', NULL,          true,  '21 days'),
  ('SEED-76.100.002-2', 'mercadolibre', 'channel', 'chilexpress', true,  '14 days'),
  ('SEED-76.100.003-3', 'mercadolibre', 'channel', NULL,          false, '9 days'),
  ('76.100.001-2', 'generic',      'channel', 'starken',     true,  '20 days'),
  ('11.111.111-1',      'generic',      'channel', NULL,          true,  '6 days'),
  ('SEED-76.100.002-2', 'generic',      'channel', NULL,          false, '12 days'),
  ('76.100.001-2', 'chilexpress',  'courier', NULL,          true,  '19 days'),
  ('SEED-76.100.002-2', 'chilexpress',  'courier', NULL,          true,  '13 days'),
  ('SEED-76.100.003-3', 'blueexpress',  'courier', NULL,          true,  '8 days'),
  ('76.100.001-2', 'blueexpress',  'courier', NULL,          true,  '18 days'),
  ('SEED-76.100.002-2', 'blueexpress',  'courier', NULL,          false, '11 days'),
  ('SEED-76.100.002-2', 'starken',      'courier', NULL,          true,  '10 days'),
  ('SEED-76.100.003-3', 'starken',      'courier', NULL,          true,  '7 days'),
  ('11.111.111-1',      'generic',      'courier', NULL,          true,  '5 days'),
  ('SEED-76.100.003-3', 'generic',      'courier', NULL,          false, '4 days')
) AS v(tax_id, provider, kind, default_courier, active, age)
JOIN companies c ON c.tax_id = v.tax_id
ORDER BY v.age DESC;
-- Tarea 07: perfiles Cliente de las empresas demo, todos con correo (sin cuenta en Keycloak: «linked» = false).
WITH p(email, username, name, phone, job_title, active, tax_id) AS (VALUES
  ('juan.perez@andesoutdoor.cl',      NULL,           'Juan Pérez',       '+56 9 1234 5678', 'Encargado de bodega', true,  '76.100.001-2'),
  ('maria.rojas@andesoutdoor.cl',     NULL,           'María Rojas',      '+56 9 2345 6789', 'Ventas',              true,  '76.100.001-2'),
  ('benjamin.cueto@andesoutdoor.cl',  NULL,           'Benjamín Cueto',   '+56 9 3456 7890', 'Logística',           false, '76.100.001-2'),
  ('esperanza.gomez@andesoutdoor.cl', NULL,           'Esperanza Gómez',  '+56 9 4567 8901', 'Recursos humanos',    true,  '76.100.001-2'),
  ('luis.fuentes@casabella.cl',       NULL,           'Luis Fuentes',     '+56 2 2345 6789', 'Jefe de tienda',      true,  'SEED-76.100.002-2'),
  ('carla.diaz@casabella.cl',         NULL,           'Carla Díaz',       NULL,              'Administración',      true,  'SEED-76.100.002-2'),
  ('pablo.carpio@tecnoplus.cl',       NULL,           'Pablo Carpio',     '+56 9 5678 9012', 'Bodega',              true,  'SEED-76.100.003-3'),
  ('rocio.vera@montanasur.cl',        NULL,           'Rocío Vera',       '+56 9 6789 0123', 'Gerencia',            true,  'SEED-76.100.004-4')
), ins AS (
  INSERT INTO users (email, username, name, role, permissions, all_companies, active, phone, job_title)
  SELECT email, username, name, 'cliente', '{}', false, active, phone, job_title FROM p
  RETURNING id, email, username
)
INSERT INTO user_companies (user_id, company_id)
SELECT ins.id, c.id FROM ins JOIN p ON p.email IS NOT DISTINCT FROM ins.email::text AND p.username IS NOT DISTINCT FROM ins.username::text
JOIN companies c ON c.tax_id = p.tax_id;
-- Camila Rojas (ficticia), perfil Cliente de Andes Outdoor. No tiene cuenta en Keycloak; si se le crea una
-- con el mismo correo, el perfil se vincula en su primer ingreso.
WITH ins AS (
  INSERT INTO users (email, name, role, permissions, all_companies, active, phone, job_title)
  VALUES ('camila.rojas@andesoutdoor.cl', 'Camila Rojas', 'cliente', '{}', false, true, '+56 9 5555 0101', 'Jefa de e-commerce')
  RETURNING id
)
INSERT INTO user_companies (user_id, company_id) SELECT ins.id, c.id FROM ins, companies c WHERE c.tax_id = '76.100.001-2';
-- Tarea 07: perfiles y solicitudes de la Empresa Demo Uno (la del Cliente de prueba cliente1):
-- 3 pendientes (una de cada tipo), 1 aprobada y 1 rechazada.
WITH p(email, name, phone, job_title, active) AS (VALUES
  ('bruno.salinas@demouno.cl', 'Bruno Salinas', '+56 9 2222 1111', 'Ventas',     true),
  ('pablo.ruiz@demouno.cl',    'Pablo Ruiz',    '+56 9 3333 1111', 'Bodega',     false),
  ('camila.soto@demouno.cl',   'Camila Soto',   '+56 9 4444 1111', 'Despachos',  true)
), ins AS (
  INSERT INTO users (email, name, role, permissions, all_companies, active, phone, job_title)
  SELECT email, name, 'cliente', '{}', false, active, phone, job_title FROM p RETURNING id
)
INSERT INTO user_companies (user_id, company_id) SELECT ins.id, c.id FROM ins, companies c WHERE c.tax_id = '11.111.111-1';

-- Tarea 08: perfiles de WeStorage (Configuración › Usuarios WeStorage), sin cuenta en Keycloak
-- («linked» = false): uno de Empaque sin correo y un Jefe de Operaciones inactivo.
INSERT INTO users (email, username, name, role, permissions, all_companies, active, phone, job_title) VALUES
  ('esperanza.gomez@seed.westorage.cl', NULL,                'Esperanza Gómez', 'empaque',          '{despacho}', true, true,  '+56 9 1234 5678', 'Empaque'),
  (NULL,                                'seed.pedro.bodega', 'Pedro Bodega',    'empaque',          '{}',         true, true,  NULL,              'Operario de bodega'),
  ('benjamin.cueto@seed.westorage.cl',  NULL,                'Benjamín Cueto',  'jefe_operaciones', '{despacho}', true, false, NULL,              'Supervisor');
-- Tarea 08 · Fase 2: una solicitud interna pendiente de perfil nuevo, pedida por el Administrador sin el permiso.
INSERT INTO profile_requests (scope, kind, profile_name, profile_email, profile_role, profile_permissions, reason, requested_by)
SELECT 'internal', 'new_profile', 'Rocío Fuentes', 'rocio.fuentes@seed.westorage.cl', 'jefe_operaciones', '{despacho}', 'Nueva supervisora del turno tarde', id
FROM users WHERE email = 'admin.lectura@nexus.local';

WITH c AS (SELECT id FROM companies WHERE tax_id = '11.111.111-1'),
     cli AS (SELECT id FROM users WHERE email = 'cliente1@nexus.local'),
     adm AS (SELECT id FROM users WHERE email = 'admin@nexus.local')
INSERT INTO profile_requests (company_id, kind, target_user_id, profile_name, profile_email, profile_phone, profile_job_title, reason,
                              status, requested_by, requested_at, reviewed_by, reviewed_at, rejection_reason)
SELECT c.id, v.kind, (SELECT id FROM users WHERE email = v.target), v.name, v.email, v.phone, v.job, v.reason,
       v.status, cli.id, now() - v.ago::interval,
       CASE WHEN v.status <> 'pending' THEN adm.id END, CASE WHEN v.status <> 'pending' THEN now() - v.ago::interval + interval '2 hours' END,
       v.rejection
FROM c, cli, adm, (VALUES
  ('new_profile',  NULL,                       'Luis Pérez',    'luis.perez@demouno.cl',  '+56 9 1234 5678', 'Encargado de bodega', 'Nuevo encargado en bodega', 'pending',  '1 hour',  NULL),
  ('deactivation', 'bruno.salinas@demouno.cl', 'Bruno Salinas', NULL,                     NULL,              NULL,                  'Ya no trabaja en la empresa', 'pending', '3 hours', NULL),
  ('activation',   'pablo.ruiz@demouno.cl',    'Pablo Ruiz',    NULL,                     NULL,              NULL,                  'Vuelve de vacaciones',      'pending',  '5 hours', NULL),
  ('new_profile',  NULL,                       'Marta Díaz',    'marta.diaz@demouno.cl',  NULL,              'Ventas',              'Reemplazo en ventas',       'approved', '3 days',  NULL),
  ('new_profile',  NULL,                       'Jorge Vidal',   'jorge.vidal@demouno.cl', NULL,              NULL,                  'Apoyo temporal',            'rejected', '5 days',  'Ya existe un perfil para esa persona')
) AS v(kind, target, name, email, phone, job, reason, status, ago, rejection);
INSERT INTO products (company_id, sku, description) VALUES
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1001', 'Mochila Wilson 18 verde, estética deportiva'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1002', 'Botella térmica 750 ml'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1003', 'Carpa 2 personas impermeable'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1004', 'Linterna frontal recargable'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1005', 'Saco de dormir -5 °C'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-1006', 'Bastón de trekking aluminio');
INSERT INTO products (company_id, sku, description) VALUES
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2001', 'Juego de sábanas 2 plazas'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2002', 'Lámpara de mesa nórdica'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2003', 'Set 6 vasos de vidrio'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2004', 'Cojín decorativo lino'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2005', 'Organizador de cocina bambú'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-2006', 'Toalla de baño algodón');
INSERT INTO products (company_id, sku, description) VALUES
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3001', 'Audífonos bluetooth TP-X1'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3002', 'Cargador USB-C 65 W'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3003', 'Mouse inalámbrico'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3004', 'Teclado mecánico compacto'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3005', 'Cable HDMI 2 m'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), 'TP-3006', 'Soporte notebook ajustable');
-- Tarea 09: 2 kits (Andes Outdoor y Casa Bella), 1 artículo inactivo y 1 con ola propia.
UPDATE products SET active = false WHERE sku = 'AO-1006' AND company_id = (SELECT id FROM companies WHERE tax_id = '76.100.001-2');
UPDATE products SET wave_code = 'PM' WHERE sku = 'AO-1003' AND company_id = (SELECT id FROM companies WHERE tax_id = '76.100.001-2');
INSERT INTO products (company_id, sku, description, type) VALUES
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), 'AO-KIT-01', 'Kit trekking: mochila y botella térmica', 'kit'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), 'CB-KIT-01', 'Kit dormitorio: sábanas y 2 cojines', 'kit');
INSERT INTO kit_components (kit_id, component_id, quantity)
SELECT k.id, c.id, v.qty FROM (VALUES
  ('AO-KIT-01', 'AO-1001', 1), ('AO-KIT-01', 'AO-1002', 1),
  ('CB-KIT-01', 'CB-2001', 1), ('CB-KIT-01', 'CB-2004', 2)
) AS v(kit, comp, qty)
JOIN products k ON k.sku = v.kit JOIN products c ON c.sku = v.comp AND c.company_id = k.company_id;

-- Reglas de ola demo INACTIVAS: sirven para ver la pantalla de configuración sin que el worker reasigne las órdenes demo
INSERT INTO wave_rules (name, position, active, courier, wave_code, created_by, updated_by) VALUES
  ('SEED · Recíbelo mañana', 900, false, 'recibelo', 'OLA-AM', 'seed', 'seed'),
  ('SEED · Mercado Envíos', 901, false, 'mercadoenvios', 'OLA-ML', 'seed', 'seed');

-- Órdenes. external_ref con forma de número de orden; fechas relativas a hoy.
INSERT INTO orders (company_id, external_ref, channel, source, courier, status, prev_status, incident_kind, note, wave_id, wms_ref, courier_code, recipient_name, recipient_phone, recipient_email, address_line, commune, region_code, dispatch_type, warehouse, rules_checked_at, handed_over_at, cancelled_at, created_at, updated_at) VALUES
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769200', 'manual', 'manual', 'recibelo', 'pending', NULL, NULL, NULL, NULL, NULL, NULL, 'Camila Soto', '+56912349200', 'camila@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'lo espejo', NULL, NULL, NULL, now() - interval '25 minutes', now() - interval '25 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769201', 'mercadolibre', 'webhook', 'mercadoenvios', 'pending', NULL, NULL, NULL, NULL, NULL, NULL, 'Diego Muñoz', '+56912349201', 'diego@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '28 minutes', now() - interval '28 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769202', 'manual', 'bulk', 'blueexpress', 'pending', NULL, NULL, NULL, NULL, NULL, NULL, 'Valentina Rojas', '+56912349202', 'valentina@correo.cl', 'Irarrázaval 3450', 'Ñuñoa', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '31 minutes', now() - interval '31 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769203', 'mercadolibre', 'webhook', 'mercadoenvios', 'validating', NULL, NULL, NULL, NULL, NULL, NULL, 'Matías González', '+56912349203', 'matías@correo.cl', 'Av. Pajaritos 2010', 'Maipú', 'RM', 'express', 'principal', NULL, NULL, NULL, now() - interval '39 minutes', now() - interval '39 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769204', 'shopify', 'webhook', 'chilexpress', 'validating', NULL, NULL, NULL, NULL, NULL, NULL, 'Fernanda Díaz', '+56912349204', 'fernanda@correo.cl', 'Vicuña Mackenna 7110', 'La Florida', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '42 minutes', now() - interval '42 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769205', 'manual', 'manual', 'recibelo', 'validated', NULL, NULL, NULL, 'OLA-AM', NULL, NULL, 'Benjamín Silva', '+56912349205', 'benjamín@correo.cl', 'San Diego 845', 'Santiago', 'RM', 'domicilio', 'lo espejo', NULL, NULL, NULL, now() - interval '105 minutes', now() - interval '105 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769206', 'manual', 'manual', 'recibelo', 'validated', NULL, NULL, NULL, 'OLA-AM', NULL, NULL, 'Antonia Pérez', '+56912349206', 'antonia@correo.cl', 'Concha y Toro 1520', 'Puente Alto', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '108 minutes', now() - interval '108 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769207', 'manual', 'bulk', 'starken', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Tomás Contreras', '+56912349207', 'tomás@correo.cl', 'Av. Vitacura 3600', 'Vitacura', 'RM', 'express', 'principal', now(), NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769208', 'shopify', 'webhook', 'blueexpress', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Javiera Morales', '+56912349208', 'javiera@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'principal', now(), NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769209', 'mercadolibre', 'webhook', 'blueexpress', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Joaquín Herrera', '+56912349209', 'joaquín@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '11:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '11:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769210', 'manual', 'manual', 'recibelo', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Camila Soto', '+56912349210', 'camila@correo.cl', 'Irarrázaval 3450', 'Ñuñoa', 'RM', 'retiro_oficina', 'lo espejo', NULL, NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '10:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '10:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769211', 'mercadolibre', 'webhook', 'mercadoenvios', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Diego Muñoz', '+56912349211', 'diego@correo.cl', 'Av. Pajaritos 2010', 'Maipú', 'RM', 'express', 'principal', NULL, NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '11 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '11 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769212', 'manual', 'bulk', 'recibelo', 'validated', NULL, NULL, NULL, NULL, NULL, NULL, 'Valentina Rojas', '+56912349212', 'valentina@correo.cl', 'Vicuña Mackenna 7110', 'La Florida', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '12 minutes') AT TIME ZONE 'America/Santiago'), ((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '12 minutes') AT TIME ZONE 'America/Santiago')),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769213', 'mercadolibre', 'webhook', 'mercadoenvios', 'picking', NULL, NULL, NULL, 'OLA-ML-213', 'INV-769213', NULL, 'Matías González', '+56912349213', 'matías@correo.cl', 'San Diego 845', 'Santiago', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '279 minutes', now() - interval '279 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769214', 'mercadolibre', 'webhook', 'mercadoenvios', 'picking', NULL, NULL, NULL, 'OLA-ML-214', 'INV-769214', NULL, 'Fernanda Díaz', '+56912349214', 'fernanda@correo.cl', 'Concha y Toro 1520', 'Puente Alto', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '282 minutes', now() - interval '282 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769215', 'manual', 'manual', 'recibelo', 'picking', NULL, NULL, NULL, 'OLA-AM-215', 'INV-769215', NULL, 'Benjamín Silva', '+56912349215', 'benjamín@correo.cl', 'Av. Vitacura 3600', 'Vitacura', 'RM', 'express', 'lo espejo', NULL, NULL, NULL, now() - interval '285 minutes', now() - interval '285 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769216', 'manual', 'manual', 'recibelo', 'picking', NULL, NULL, NULL, 'OLA-AM-216', 'INV-769216', NULL, 'Antonia Pérez', '+56912349216', 'antonia@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '288 minutes', now() - interval '288 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769217', 'manual', 'bulk', 'blueexpress', 'picked', NULL, NULL, NULL, 'OLA-ML-217', 'INV-769217', NULL, 'Tomás Contreras', '+56912349217', 'tomás@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '351 minutes', now() - interval '351 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769218', 'manual', 'bulk', 'blueexpress', 'picked', NULL, NULL, NULL, 'OLA-ML-218', 'INV-769218', NULL, 'Javiera Morales', '+56912349218', 'javiera@correo.cl', 'Irarrázaval 3450', 'Ñuñoa', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '354 minutes', now() - interval '354 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769219', 'mercadolibre', 'webhook', 'mercadoenvios', 'picked', NULL, NULL, NULL, 'OLA-ML-219', 'INV-769219', NULL, 'Joaquín Herrera', '+56912349219', 'joaquín@correo.cl', 'Av. Pajaritos 2010', 'Maipú', 'RM', 'express', 'principal', NULL, NULL, NULL, now() - interval '357 minutes', now() - interval '357 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769220', 'mercadolibre', 'webhook', 'mercadoenvios', 'picked', NULL, NULL, NULL, 'OLA-ML-220', 'INV-769220', NULL, 'Camila Soto', '+56912349220', 'camila@correo.cl', 'Vicuña Mackenna 7110', 'La Florida', 'RM', 'domicilio', 'lo espejo', NULL, NULL, NULL, now() - interval '360 minutes', now() - interval '360 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769221', 'manual', 'manual', 'recibelo', 'packing', NULL, NULL, NULL, 'OLA-AM-221', 'INV-769221', NULL, 'Diego Muñoz', '+56912349221', 'diego@correo.cl', 'San Diego 845', 'Santiago', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '393 minutes', now() - interval '393 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769222', 'manual', 'manual', 'recibelo', 'packing', NULL, NULL, NULL, 'OLA-AM-222', 'INV-769222', NULL, 'Valentina Rojas', '+56912349222', 'valentina@correo.cl', 'Concha y Toro 1520', 'Puente Alto', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '396 minutes', now() - interval '396 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769223', 'mercadolibre', 'webhook', 'mercadoenvios', 'packing', NULL, NULL, NULL, 'OLA-ML-223', 'INV-769223', NULL, 'Matías González', '+56912349223', 'matías@correo.cl', 'Av. Vitacura 3600', 'Vitacura', 'RM', 'express', 'principal', NULL, NULL, NULL, now() - interval '399 minutes', now() - interval '399 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769224', 'mercadolibre', 'webhook', 'mercadoenvios', 'packing', NULL, NULL, NULL, 'OLA-ML-224', 'INV-769224', NULL, 'Fernanda Díaz', '+56912349224', 'fernanda@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '402 minutes', now() - interval '402 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769225', 'mercadolibre', 'webhook', 'mercadoenvios', 'ready_pickup', NULL, NULL, NULL, 'OLA-ML-225', 'INV-769225', 'OW257769225', 'Benjamín Silva', '+56912349225', 'benjamín@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'lo espejo', NULL, NULL, NULL, now() - interval '495 minutes', now() - interval '495 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769226', 'mercadolibre', 'webhook', 'mercadoenvios', 'ready_pickup', NULL, NULL, NULL, 'OLA-ML-226', 'INV-769226', 'OW257769226', 'Antonia Pérez', '+56912349226', 'antonia@correo.cl', 'Irarrázaval 3450', 'Ñuñoa', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '498 minutes', now() - interval '498 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769227', 'manual', 'bulk', 'blueexpress', 'ready_pickup', NULL, NULL, NULL, 'OLA-ML-227', 'INV-769227', 'OW257769227', 'Tomás Contreras', '+56912349227', 'tomás@correo.cl', 'Av. Pajaritos 2010', 'Maipú', 'RM', 'express', 'principal', NULL, NULL, NULL, now() - interval '501 minutes', now() - interval '501 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769228', 'manual', 'bulk', 'blueexpress', 'ready_pickup', NULL, NULL, NULL, 'OLA-ML-228', 'INV-769228', 'OW257769228', 'Javiera Morales', '+56912349228', 'javiera@correo.cl', 'Vicuña Mackenna 7110', 'La Florida', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '504 minutes', now() - interval '504 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769229', 'manual', 'manual', 'recibelo', 'ready_pickup', NULL, NULL, NULL, 'OLA-AM-229', 'INV-769229', 'OW257769229', 'Joaquín Herrera', '+56912349229', 'joaquín@correo.cl', 'San Diego 845', 'Santiago', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '507 minutes', now() - interval '507 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769230', 'mercadolibre', 'webhook', 'mercadoenvios', 'handed_over', NULL, NULL, NULL, 'OLA-ML-230', 'INV-769230', 'OW257769230', 'Camila Soto', '+56912349230', 'camila@correo.cl', 'Concha y Toro 1520', 'Puente Alto', 'RM', 'retiro_oficina', 'lo espejo', NULL, now() - interval '1530 minutes', NULL, now() - interval '1590 minutes', now() - interval '1590 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769231', 'mercadolibre', 'webhook', 'mercadoenvios', 'handed_over', NULL, NULL, NULL, 'OLA-ML-231', 'INV-769231', 'OW257769231', 'Diego Muñoz', '+56912349231', 'diego@correo.cl', 'Av. Vitacura 3600', 'Vitacura', 'RM', 'express', 'principal', NULL, now() - interval '1533 minutes', NULL, now() - interval '1593 minutes', now() - interval '1593 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769232', 'mercadolibre', 'webhook', 'mercadoenvios', 'incident', 'ready_pickup', 'courier_cobertura', 'Courier no llega a la dirección', 'OLA-ML-232', 'INV-769232', 'OW257769232', 'Valentina Rojas', '+56912349232', 'valentina@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '456 minutes', now() - interval '456 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769233', 'manual', 'manual', 'recibelo', 'incident', 'packing', 'diferencia_empaque', 'Falta 1 unidad de AO-1002 al verificar', 'OLA-AM-233', 'INV-769233', NULL, 'Matías González', '+56912349233', 'matías@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '459 minutes', now() - interval '459 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769234', 'manual', 'bulk', 'blueexpress', 'incident', 'pending', 'datos', 'Dirección incompleta: falta número', NULL, NULL, NULL, 'Fernanda Díaz', '+56912349234', 'fernanda@correo.cl', 'Irarrázaval 3450', 'Ñuñoa', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '462 minutes', now() - interval '462 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769235', 'manual', 'manual', 'starken', 'incident', 'validated', 'invas', 'Invas no respondió tras 5 intentos', 'OLA-ST', NULL, NULL, 'Benjamín Silva', '+56912349235', 'benjamín@correo.cl', 'Av. Pajaritos 2010', 'Maipú', 'RM', 'express', 'lo espejo', NULL, NULL, NULL, now() - interval '465 minutes', now() - interval '465 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769236', 'shopify', 'webhook', 'chilexpress', 'incident', 'picking', 'cancelacion', 'Cliente pidió cancelar con la orden en preparación', 'OLA-ML-236', 'INV-769236', NULL, 'Antonia Pérez', '+56912349236', 'antonia@correo.cl', 'Vicuña Mackenna 7110', 'La Florida', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '468 minutes', now() - interval '468 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769237', 'mercadolibre', 'webhook', 'mercadoenvios', 'voided', 'validating', NULL, 'Sin stock: AO-1003 (falta 1)', NULL, NULL, NULL, 'Tomás Contreras', '+56912349237', 'tomás@correo.cl', 'San Diego 845', 'Santiago', 'RM', 'domicilio', 'principal', NULL, NULL, NULL, now() - interval '311 minutes', now() - interval '311 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769238', 'manual', 'bulk', 'blueexpress', 'voided', 'validating', NULL, 'Sin stock: CB-2002 (faltan 2)', NULL, NULL, NULL, 'Javiera Morales', '+56912349238', 'javiera@correo.cl', 'Concha y Toro 1520', 'Puente Alto', 'RM', 'retiro_oficina', 'principal', NULL, NULL, NULL, now() - interval '314 minutes', now() - interval '314 minutes'),
  ((SELECT id FROM companies WHERE tax_id = '76.100.001-2'), '48257769239', 'manual', 'manual', 'recibelo', 'voided', 'validating', NULL, 'Sin stock: TP-3004 (falta 1)', NULL, NULL, NULL, 'Joaquín Herrera', '+56912349239', 'joaquín@correo.cl', 'Av. Vitacura 3600', 'Vitacura', 'RM', 'express', 'principal', NULL, NULL, NULL, now() - interval '317 minutes', now() - interval '317 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.002-2'), '48257769240', 'manual', 'manual', 'recibelo', 'cancelled', 'pending', NULL, 'Cliente se arrepintió de la compra', NULL, NULL, NULL, 'Camila Soto', '+56912349240', 'camila@correo.cl', 'Av. Los Militares 5225', 'Las Condes', 'RM', 'domicilio', 'lo espejo', NULL, NULL, now() - interval '990 minutes', now() - interval '1020 minutes', now() - interval '1020 minutes'),
  ((SELECT id FROM companies WHERE tax_id = 'SEED-76.100.003-3'), '48257769241', 'mercadolibre', 'webhook', 'mercadoenvios', 'cancelled', 'pending', NULL, 'Venta anulada en Mercado Libre', NULL, NULL, NULL, 'Diego Muñoz', '+56912349241', 'diego@correo.cl', 'Av. Providencia 1208', 'Providencia', 'RM', 'domicilio', 'principal', NULL, NULL, now() - interval '993 minutes', now() - interval '1023 minutes', now() - interval '1023 minutes');

-- Líneas de orden
INSERT INTO order_items (order_id, sku, quantity)
SELECT o.id, v.sku, v.qty FROM (VALUES
  ('48257769200', 'AO-1001', 1),
  ('48257769201', 'CB-2002', 2),
  ('48257769201', 'CB-2003', 3),
  ('48257769202', 'TP-3003', 3),
  ('48257769202', 'TP-3004', 1),
  ('48257769202', 'TP-3005', 2),
  ('48257769203', 'AO-1004', 1),
  ('48257769204', 'CB-2005', 2),
  ('48257769204', 'CB-2006', 3),
  ('48257769205', 'TP-3006', 3),
  ('48257769205', 'TP-3001', 1),
  ('48257769205', 'TP-3002', 2),
  ('48257769206', 'AO-1001', 1),
  ('48257769207', 'CB-2002', 2),
  ('48257769207', 'CB-2003', 3),
  ('48257769208', 'TP-3003', 3),
  ('48257769208', 'TP-3004', 1),
  ('48257769208', 'TP-3005', 2),
  ('48257769209', 'AO-1004', 1),
  ('48257769210', 'CB-2005', 2),
  ('48257769210', 'CB-2006', 3),
  ('48257769211', 'TP-3006', 3),
  ('48257769211', 'TP-3001', 1),
  ('48257769211', 'TP-3002', 2),
  ('48257769212', 'AO-1001', 1),
  ('48257769213', 'CB-2002', 2),
  ('48257769213', 'CB-2003', 3),
  ('48257769214', 'TP-3003', 3),
  ('48257769214', 'TP-3004', 1),
  ('48257769214', 'TP-3005', 2),
  ('48257769215', 'AO-1004', 1),
  ('48257769216', 'CB-2005', 2),
  ('48257769216', 'CB-2006', 3),
  ('48257769217', 'TP-3006', 3),
  ('48257769217', 'TP-3001', 1),
  ('48257769217', 'TP-3002', 2),
  ('48257769218', 'AO-1001', 1),
  ('48257769219', 'CB-2002', 2),
  ('48257769219', 'CB-2003', 3),
  ('48257769220', 'TP-3003', 3),
  ('48257769220', 'TP-3004', 1),
  ('48257769220', 'TP-3005', 2),
  ('48257769221', 'AO-1004', 1),
  ('48257769222', 'CB-2005', 2),
  ('48257769222', 'CB-2006', 3),
  ('48257769223', 'TP-3006', 3),
  ('48257769223', 'TP-3001', 1),
  ('48257769223', 'TP-3002', 2),
  ('48257769224', 'AO-1001', 1),
  ('48257769225', 'CB-2002', 2),
  ('48257769225', 'CB-2003', 3),
  ('48257769226', 'TP-3003', 3),
  ('48257769226', 'TP-3004', 1),
  ('48257769226', 'TP-3005', 2),
  ('48257769227', 'AO-1004', 1),
  ('48257769228', 'CB-2005', 2),
  ('48257769228', 'CB-2006', 3),
  ('48257769229', 'TP-3006', 3),
  ('48257769229', 'TP-3001', 1),
  ('48257769229', 'TP-3002', 2),
  ('48257769230', 'AO-1001', 1),
  ('48257769231', 'CB-2002', 2),
  ('48257769231', 'CB-2003', 3),
  ('48257769232', 'TP-3003', 3),
  ('48257769232', 'TP-3004', 1),
  ('48257769232', 'TP-3005', 2),
  ('48257769233', 'AO-1004', 1),
  ('48257769234', 'CB-2005', 2),
  ('48257769234', 'CB-2006', 3),
  ('48257769235', 'TP-3006', 3),
  ('48257769235', 'TP-3001', 1),
  ('48257769235', 'TP-3002', 2),
  ('48257769236', 'AO-1001', 1),
  ('48257769237', 'CB-2002', 2),
  ('48257769237', 'CB-2003', 3),
  ('48257769238', 'TP-3003', 3),
  ('48257769238', 'TP-3004', 1),
  ('48257769238', 'TP-3005', 2),
  ('48257769239', 'AO-1004', 1),
  ('48257769240', 'CB-2005', 2),
  ('48257769240', 'CB-2006', 3),
  ('48257769241', 'TP-3006', 3),
  ('48257769241', 'TP-3001', 1),
  ('48257769241', 'TP-3002', 2)
) AS v(ref, sku, qty)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Historial (mismos event_type/event que usa orders-service)
INSERT INTO order_events (order_id, event_type, event, from_status, to_status, actor, reason, occurred_at)
SELECT o.id, v.et, v.ev, v.fr, v.tos, v.actor, v.reason, v.at FROM (VALUES
  ('48257769200', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '25 minutes') + interval '0 minutes'),
  ('48257769201', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '28 minutes') + interval '0 minutes'),
  ('48257769202', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '31 minutes') + interval '0 minutes'),
  ('48257769203', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '39 minutes') + interval '0 minutes'),
  ('48257769203', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '39 minutes') + interval '19 minutes'),
  ('48257769204', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '42 minutes') + interval '0 minutes'),
  ('48257769204', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '42 minutes') + interval '21 minutes'),
  ('48257769205', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '105 minutes') + interval '0 minutes'),
  ('48257769205', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '105 minutes') + interval '26 minutes'),
  ('48257769205', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '105 minutes') + interval '52 minutes'),
  ('48257769205', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '105 minutes') + interval '78 minutes'),
  ('48257769206', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '108 minutes') + interval '0 minutes'),
  ('48257769206', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '108 minutes') + interval '27 minutes'),
  ('48257769206', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '108 minutes') + interval '54 minutes'),
  ('48257769206', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '108 minutes') + interval '81 minutes'),
  ('48257769207', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769207', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago')) + interval '27 minutes'),
  ('48257769207', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago')) + interval '55 minutes'),
  ('48257769207', 'rule', 'no_wave', NULL, NULL, 'Sistema', 'Ninguna regla de ola coincide', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '7 minutes') AT TIME ZONE 'America/Santiago')) + interval '83 minutes'),
  ('48257769208', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769208', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago')) + interval '28 minutes'),
  ('48257769208', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago')) + interval '57 minutes'),
  ('48257769208', 'rule', 'no_wave', NULL, NULL, 'Sistema', 'Ninguna regla de ola coincide', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '8 minutes') AT TIME ZONE 'America/Santiago')) + interval '85 minutes'),
  ('48257769209', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '11:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769209', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '11:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '1 minutes'),
  ('48257769209', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '11:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '2 minutes'),
  ('48257769210', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '10:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769210', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '10:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '1 minutes'),
  ('48257769210', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '10:00' + interval '25 minutes') AT TIME ZONE 'America/Santiago')) + interval '2 minutes'),
  ('48257769211', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '11 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769211', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '11 minutes') AT TIME ZONE 'America/Santiago')) + interval '41 minutes'),
  ('48257769211', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '11 minutes') AT TIME ZONE 'America/Santiago')) + interval '82 minutes'),
  ('48257769212', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '12 minutes') AT TIME ZONE 'America/Santiago')) + interval '0 minutes'),
  ('48257769212', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '12 minutes') AT TIME ZONE 'America/Santiago')) + interval '42 minutes'),
  ('48257769212', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (((date_trunc('day', now() AT TIME ZONE 'America/Santiago') + time '06:30' + interval '12 minutes') AT TIME ZONE 'America/Santiago')) + interval '84 minutes'),
  ('48257769213', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '279 minutes') + interval '0 minutes'),
  ('48257769213', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '279 minutes') + interval '55 minutes'),
  ('48257769213', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '279 minutes') + interval '111 minutes'),
  ('48257769213', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '279 minutes') + interval '167 minutes'),
  ('48257769213', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '279 minutes') + interval '223 minutes'),
  ('48257769214', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '282 minutes') + interval '0 minutes'),
  ('48257769214', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '282 minutes') + interval '56 minutes'),
  ('48257769214', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '282 minutes') + interval '112 minutes'),
  ('48257769214', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '282 minutes') + interval '169 minutes'),
  ('48257769214', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '282 minutes') + interval '225 minutes'),
  ('48257769215', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '285 minutes') + interval '0 minutes'),
  ('48257769215', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '285 minutes') + interval '57 minutes'),
  ('48257769215', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '285 minutes') + interval '114 minutes'),
  ('48257769215', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '285 minutes') + interval '171 minutes'),
  ('48257769215', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '285 minutes') + interval '228 minutes'),
  ('48257769216', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '288 minutes') + interval '0 minutes'),
  ('48257769216', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '288 minutes') + interval '57 minutes'),
  ('48257769216', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '288 minutes') + interval '115 minutes'),
  ('48257769216', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '288 minutes') + interval '172 minutes'),
  ('48257769216', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '288 minutes') + interval '230 minutes'),
  ('48257769217', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '351 minutes') + interval '0 minutes'),
  ('48257769217', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '351 minutes') + interval '58 minutes'),
  ('48257769217', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '351 minutes') + interval '117 minutes'),
  ('48257769217', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '351 minutes') + interval '175 minutes'),
  ('48257769217', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '351 minutes') + interval '234 minutes'),
  ('48257769217', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '351 minutes') + interval '292 minutes'),
  ('48257769218', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '354 minutes') + interval '0 minutes'),
  ('48257769218', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '354 minutes') + interval '59 minutes'),
  ('48257769218', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '354 minutes') + interval '118 minutes'),
  ('48257769218', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '354 minutes') + interval '177 minutes'),
  ('48257769218', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '354 minutes') + interval '236 minutes'),
  ('48257769218', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '354 minutes') + interval '295 minutes'),
  ('48257769219', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '357 minutes') + interval '0 minutes'),
  ('48257769219', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '357 minutes') + interval '59 minutes'),
  ('48257769219', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '357 minutes') + interval '119 minutes'),
  ('48257769219', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '357 minutes') + interval '178 minutes'),
  ('48257769219', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '357 minutes') + interval '238 minutes'),
  ('48257769219', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '357 minutes') + interval '297 minutes'),
  ('48257769220', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '360 minutes') + interval '0 minutes'),
  ('48257769220', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '360 minutes') + interval '60 minutes'),
  ('48257769220', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '360 minutes') + interval '120 minutes'),
  ('48257769220', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '360 minutes') + interval '180 minutes'),
  ('48257769220', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '360 minutes') + interval '240 minutes'),
  ('48257769220', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '360 minutes') + interval '300 minutes'),
  ('48257769221', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '393 minutes') + interval '0 minutes'),
  ('48257769221', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '393 minutes') + interval '56 minutes'),
  ('48257769221', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '393 minutes') + interval '112 minutes'),
  ('48257769221', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '393 minutes') + interval '168 minutes'),
  ('48257769221', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '393 minutes') + interval '224 minutes'),
  ('48257769221', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '393 minutes') + interval '280 minutes'),
  ('48257769221', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '393 minutes') + interval '336 minutes'),
  ('48257769222', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '396 minutes') + interval '0 minutes'),
  ('48257769222', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '396 minutes') + interval '56 minutes'),
  ('48257769222', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '396 minutes') + interval '113 minutes'),
  ('48257769222', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '396 minutes') + interval '169 minutes'),
  ('48257769222', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '396 minutes') + interval '226 minutes'),
  ('48257769222', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '396 minutes') + interval '282 minutes'),
  ('48257769222', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '396 minutes') + interval '339 minutes'),
  ('48257769223', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '399 minutes') + interval '0 minutes'),
  ('48257769223', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '399 minutes') + interval '57 minutes'),
  ('48257769223', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '399 minutes') + interval '114 minutes'),
  ('48257769223', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '399 minutes') + interval '171 minutes'),
  ('48257769223', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '399 minutes') + interval '228 minutes'),
  ('48257769223', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '399 minutes') + interval '285 minutes'),
  ('48257769223', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '399 minutes') + interval '342 minutes'),
  ('48257769224', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '402 minutes') + interval '0 minutes'),
  ('48257769224', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '402 minutes') + interval '57 minutes'),
  ('48257769224', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '402 minutes') + interval '114 minutes'),
  ('48257769224', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '402 minutes') + interval '172 minutes'),
  ('48257769224', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '402 minutes') + interval '229 minutes'),
  ('48257769224', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '402 minutes') + interval '287 minutes'),
  ('48257769224', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '402 minutes') + interval '344 minutes'),
  ('48257769225', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '495 minutes') + interval '0 minutes'),
  ('48257769225', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '495 minutes') + interval '49 minutes'),
  ('48257769225', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '495 minutes') + interval '99 minutes'),
  ('48257769225', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '495 minutes') + interval '148 minutes'),
  ('48257769225', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '495 minutes') + interval '198 minutes'),
  ('48257769225', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '495 minutes') + interval '247 minutes'),
  ('48257769225', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '495 minutes') + interval '297 minutes'),
  ('48257769225', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '495 minutes') + interval '346 minutes'),
  ('48257769225', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '495 minutes') + interval '396 minutes'),
  ('48257769225', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '495 minutes') + interval '445 minutes'),
  ('48257769226', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '498 minutes') + interval '0 minutes'),
  ('48257769226', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '498 minutes') + interval '49 minutes'),
  ('48257769226', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '498 minutes') + interval '99 minutes'),
  ('48257769226', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '498 minutes') + interval '149 minutes'),
  ('48257769226', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '498 minutes') + interval '199 minutes'),
  ('48257769226', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '498 minutes') + interval '249 minutes'),
  ('48257769226', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '498 minutes') + interval '298 minutes'),
  ('48257769226', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '498 minutes') + interval '348 minutes'),
  ('48257769226', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '498 minutes') + interval '398 minutes'),
  ('48257769226', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '498 minutes') + interval '448 minutes'),
  ('48257769227', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '501 minutes') + interval '0 minutes'),
  ('48257769227', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '501 minutes') + interval '50 minutes'),
  ('48257769227', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '501 minutes') + interval '100 minutes'),
  ('48257769227', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '501 minutes') + interval '150 minutes'),
  ('48257769227', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '501 minutes') + interval '200 minutes'),
  ('48257769227', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '501 minutes') + interval '250 minutes'),
  ('48257769227', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '501 minutes') + interval '300 minutes'),
  ('48257769227', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '501 minutes') + interval '350 minutes'),
  ('48257769227', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '501 minutes') + interval '400 minutes'),
  ('48257769227', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '501 minutes') + interval '450 minutes'),
  ('48257769228', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '504 minutes') + interval '0 minutes'),
  ('48257769228', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '504 minutes') + interval '50 minutes'),
  ('48257769228', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '504 minutes') + interval '100 minutes'),
  ('48257769228', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '504 minutes') + interval '151 minutes'),
  ('48257769228', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '504 minutes') + interval '201 minutes'),
  ('48257769228', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '504 minutes') + interval '252 minutes'),
  ('48257769228', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '504 minutes') + interval '302 minutes'),
  ('48257769228', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '504 minutes') + interval '352 minutes'),
  ('48257769228', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '504 minutes') + interval '403 minutes'),
  ('48257769228', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '504 minutes') + interval '453 minutes'),
  ('48257769229', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '507 minutes') + interval '0 minutes'),
  ('48257769229', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '507 minutes') + interval '50 minutes'),
  ('48257769229', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '507 minutes') + interval '101 minutes'),
  ('48257769229', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '507 minutes') + interval '152 minutes'),
  ('48257769229', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '507 minutes') + interval '202 minutes'),
  ('48257769229', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '507 minutes') + interval '253 minutes'),
  ('48257769229', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '507 minutes') + interval '304 minutes'),
  ('48257769229', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '507 minutes') + interval '354 minutes'),
  ('48257769229', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '507 minutes') + interval '405 minutes'),
  ('48257769229', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '507 minutes') + interval '456 minutes'),
  ('48257769230', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '1590 minutes') + interval '0 minutes'),
  ('48257769230', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '1590 minutes') + interval '132 minutes'),
  ('48257769230', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '1590 minutes') + interval '265 minutes'),
  ('48257769230', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '1590 minutes') + interval '397 minutes'),
  ('48257769230', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '1590 minutes') + interval '530 minutes'),
  ('48257769230', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '1590 minutes') + interval '662 minutes'),
  ('48257769230', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '1590 minutes') + interval '795 minutes'),
  ('48257769230', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '1590 minutes') + interval '927 minutes'),
  ('48257769230', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '1590 minutes') + interval '1060 minutes'),
  ('48257769230', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '1590 minutes') + interval '1192 minutes'),
  ('48257769230', 'manifest', 'add', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '1590 minutes') + interval '1325 minutes'),
  ('48257769230', 'status_change', 'hand_over', 'ready_pickup', 'handed_over', 'Marco Rojas Pérez', 'Retiro confirmado', (now() - interval '1590 minutes') + interval '1457 minutes'),
  ('48257769231', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '1593 minutes') + interval '0 minutes'),
  ('48257769231', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '1593 minutes') + interval '132 minutes'),
  ('48257769231', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '1593 minutes') + interval '265 minutes'),
  ('48257769231', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '1593 minutes') + interval '398 minutes'),
  ('48257769231', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '1593 minutes') + interval '531 minutes'),
  ('48257769231', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '1593 minutes') + interval '663 minutes'),
  ('48257769231', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '1593 minutes') + interval '796 minutes'),
  ('48257769231', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '1593 minutes') + interval '929 minutes'),
  ('48257769231', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '1593 minutes') + interval '1062 minutes'),
  ('48257769231', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '1593 minutes') + interval '1194 minutes'),
  ('48257769231', 'manifest', 'add', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '1593 minutes') + interval '1327 minutes'),
  ('48257769231', 'status_change', 'hand_over', 'ready_pickup', 'handed_over', 'Marco Rojas Pérez', 'Retiro confirmado', (now() - interval '1593 minutes') + interval '1460 minutes'),
  ('48257769232', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '456 minutes') + interval '0 minutes'),
  ('48257769232', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '456 minutes') + interval '41 minutes'),
  ('48257769232', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '456 minutes') + interval '82 minutes'),
  ('48257769232', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '456 minutes') + interval '124 minutes'),
  ('48257769232', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '456 minutes') + interval '165 minutes'),
  ('48257769232', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '456 minutes') + interval '207 minutes'),
  ('48257769232', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '456 minutes') + interval '248 minutes'),
  ('48257769232', 'packages', 'register', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '456 minutes') + interval '290 minutes'),
  ('48257769232', 'print', 'label', NULL, NULL, 'Paola Pérez', NULL, (now() - interval '456 minutes') + interval '331 minutes'),
  ('48257769232', 'status_change', 'packed', 'packing', 'ready_pickup', 'Paola Pérez', NULL, (now() - interval '456 minutes') + interval '373 minutes'),
  ('48257769232', 'status_change', 'incident', 'ready_pickup', 'incident', 'Marco Rojas Pérez', 'Courier no llega a la dirección', (now() - interval '456 minutes') + interval '414 minutes'),
  ('48257769233', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '459 minutes') + interval '0 minutes'),
  ('48257769233', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '459 minutes') + interval '57 minutes'),
  ('48257769233', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '459 minutes') + interval '114 minutes'),
  ('48257769233', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '459 minutes') + interval '172 minutes'),
  ('48257769233', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '459 minutes') + interval '229 minutes'),
  ('48257769233', 'status_change', 'pick_confirmed', 'picking', 'picked', 'Invas', NULL, (now() - interval '459 minutes') + interval '286 minutes'),
  ('48257769233', 'status_change', 'start_packing', 'picked', 'packing', 'Paola Pérez', NULL, (now() - interval '459 minutes') + interval '344 minutes'),
  ('48257769233', 'status_change', 'incident', 'packing', 'incident', 'Marco Rojas Pérez', 'Falta 1 unidad de AO-1002 al verificar', (now() - interval '459 minutes') + interval '401 minutes'),
  ('48257769234', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '462 minutes') + interval '0 minutes'),
  ('48257769234', 'status_change', 'incident', 'pending', 'incident', 'Marco Rojas Pérez', 'Dirección incompleta: falta número', (now() - interval '462 minutes') + interval '231 minutes'),
  ('48257769235', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '465 minutes') + interval '0 minutes'),
  ('48257769235', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '465 minutes') + interval '116 minutes'),
  ('48257769235', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '465 minutes') + interval '232 minutes'),
  ('48257769235', 'status_change', 'incident', 'validated', 'incident', 'Invas', 'Invas no respondió tras 5 intentos', (now() - interval '465 minutes') + interval '348 minutes'),
  ('48257769236', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '468 minutes') + interval '0 minutes'),
  ('48257769236', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '468 minutes') + interval '78 minutes'),
  ('48257769236', 'status_change', 'validate', 'validating', 'validated', 'Sistema', 'Stock disponible en Invas', (now() - interval '468 minutes') + interval '156 minutes'),
  ('48257769236', 'wave_requested', 'assign_wave', NULL, NULL, 'Marco Rojas Pérez', NULL, (now() - interval '468 minutes') + interval '234 minutes'),
  ('48257769236', 'status_change', 'wave_confirmed', 'validated', 'picking', 'Invas', NULL, (now() - interval '468 minutes') + interval '312 minutes'),
  ('48257769236', 'status_change', 'incident', 'picking', 'incident', 'Marco Rojas Pérez', 'Cliente pidió cancelar con la orden en preparación', (now() - interval '468 minutes') + interval '390 minutes'),
  ('48257769237', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '311 minutes') + interval '0 minutes'),
  ('48257769237', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '311 minutes') + interval '103 minutes'),
  ('48257769237', 'status_change', 'void', 'validating', 'voided', 'Sistema', 'Sin stock: AO-1003 (falta 1)', (now() - interval '311 minutes') + interval '207 minutes'),
  ('48257769238', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '314 minutes') + interval '0 minutes'),
  ('48257769238', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '314 minutes') + interval '104 minutes'),
  ('48257769238', 'status_change', 'void', 'validating', 'voided', 'Sistema', 'Sin stock: CB-2002 (faltan 2)', (now() - interval '314 minutes') + interval '209 minutes'),
  ('48257769239', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '317 minutes') + interval '0 minutes'),
  ('48257769239', 'status_change', 'start_validation', 'pending', 'validating', 'Sistema', NULL, (now() - interval '317 minutes') + interval '105 minutes'),
  ('48257769239', 'status_change', 'void', 'validating', 'voided', 'Sistema', 'Sin stock: TP-3004 (falta 1)', (now() - interval '317 minutes') + interval '211 minutes'),
  ('48257769240', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '1020 minutes') + interval '0 minutes'),
  ('48257769240', 'status_change', 'cancel', 'pending', 'cancelled', 'Marco Rojas Pérez', 'Cliente se arrepintió de la compra', (now() - interval '1020 minutes') + interval '510 minutes'),
  ('48257769241', 'created', 'create', NULL, 'pending', 'Sistema', NULL, (now() - interval '1023 minutes') + interval '0 minutes'),
  ('48257769241', 'status_change', 'cancel', 'pending', 'cancelled', 'Marco Rojas Pérez', 'Venta anulada en Mercado Libre', (now() - interval '1023 minutes') + interval '511 minutes')
) AS v(ref, et, ev, fr, tos, actor, reason, at)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Bultos: código NX-{orden}-{n}
INSERT INTO order_packages (order_id, code, weight_kg, length_cm, width_cm, height_cm)
SELECT o.id, 'NX-' || o.id || '-' || v.n, 1.5 * v.n, 40, 30, 20 FROM (VALUES
  ('48257769223', 1),
  ('48257769224', 1),
  ('48257769225', 1),
  ('48257769226', 1),
  ('48257769227', 1),
  ('48257769227', 2),
  ('48257769228', 1),
  ('48257769228', 2),
  ('48257769229', 1),
  ('48257769230', 1),
  ('48257769231', 1),
  ('48257769232', 1),
  ('48257769233', 1)
) AS v(ref, n)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Etiquetas (documento simulado, el archivo no existe en el almacenamiento)
INSERT INTO order_documents (order_id, company_id, kind, filename, content_type, size_bytes, sha256, storage_key, uploaded_by)
SELECT o.id, o.company_id, 'etiqueta', 'EQT-' || o.id || '.pdf', 'application/pdf', 48213, md5(o.external_ref) || md5(o.external_ref || 'x'), 'seed/' || o.external_ref || '/etiqueta.pdf', 'seed' FROM (VALUES
  ('48257769225'),
  ('48257769226'),
  ('48257769227'),
  ('48257769228'),
  ('48257769229'),
  ('48257769230'),
  ('48257769231'),
  ('48257769232')
) AS v(ref)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Manifiestos: uno cerrado (Entregadas) y uno abierto (Lista para retiro de Mercado Envíos)
INSERT INTO manifests (courier, status, created_by, created_at, closed_by, closed_at, picker_name, picker_id, vehicle_plate, notes)
VALUES ('mercadoenvios', 'closed', 'Marco Rojas Pérez', now() - interval '1 day', 'Marco Rojas Pérez', now() - interval '23 hours',
        'Luis Carrasco', '15.234.567-8', 'RT-KP-21', 'SEED'),
       ('mercadoenvios', 'open', 'Marco Rojas Pérez', now() - interval '1 hour', NULL, NULL, NULL, NULL, NULL, 'SEED');
INSERT INTO manifest_lines (manifest_id, order_id, status)
SELECT m.id, o.id, CASE WHEN o.status = 'handed_over' THEN 'delivered' ELSE 'included' END
FROM orders o JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001)
JOIN manifests m ON m.notes = 'SEED' AND m.courier = o.courier
                AND m.status = CASE WHEN o.status = 'handed_over' THEN 'closed' ELSE 'open' END
WHERE o.courier = 'mercadoenvios' AND o.status IN ('handed_over', 'ready_pickup')
  -- El manifiesto abierto lleva solo órdenes con etiqueta y bultos escaneados: 48257769226 tiene la etiqueta pendiente.
  AND o.external_ref <> '48257769226';
INSERT INTO manifest_scans (manifest_id, package_id, scanned_by, scanned_at)
SELECT ml.manifest_id, p.id, 'Marco Rojas Pérez', CASE WHEN m.status = 'closed' THEN now() - interval '23 hours' ELSE now() - interval '30 minutes' END
FROM manifest_lines ml JOIN manifests m ON m.id = ml.manifest_id AND m.notes = 'SEED'
JOIN order_packages p ON p.order_id = ml.order_id;

-- Trabajos de asignación a Invas: uno en cola y uno que agotó los 5 intentos
INSERT INTO job_outbox (id, type, company_id, order_id, payload, attempts, last_error, published_at, failed_at)
SELECT 'assign_wave:' || o.id || ':' || v.wave, 'assign_wave', o.company_id, o.id, jsonb_build_object('wave_id', v.wave), v.att, v.err, now() - interval '5 minutes', v.failed
FROM (VALUES
  ('48257769205', 'OLA-AM', 1, NULL, NULL::timestamptz),
  ('48257769206', 'OLA-AM', 1, NULL, NULL::timestamptz),
  ('48257769235', 'OLA-ST', 5, 'Invas no responde (timeout 30 s)', now())
) AS v(ref, wave, att, err, failed)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Dar acceso a las empresas demo a los usuarios que no ven todas
INSERT INTO user_companies (user_id, company_id)
SELECT u.id, c.id FROM users u CROSS JOIN companies c
WHERE (c.tax_id LIKE 'SEED-%' OR c.id = 900001) AND u.all_companies = false AND u.role <> 'cliente'
ON CONFLICT DO NOTHING;

-- Recordatorios del Home (como el mockup) para los perfiles demo: Administrador, Jefe de Operaciones,
-- Empaque y Cliente. La fecha es la de Chile, no la del servidor (UTC), para que «Hoy» sea hoy.
INSERT INTO user_notes (user_id, body, due_date, done, done_at)
SELECT u.id, v.body, (now() AT TIME ZONE 'America/Santiago')::date + v.d, v.done, CASE WHEN v.done THEN now() END
FROM users u CROSS JOIN (VALUES
  ('Revisar órdenes con stock pendiente', 0, false),
  ('Revisar integración WooCommerce', -1, true),
  ('Confirmar recepción en Bodega San Bernardo', 1, false),
  ('Hablar con equipo de análisis por sugerencia en plataforma', 3, false)
) AS v(body, d, done)
WHERE u.role IN ('admin', 'jefe_operaciones', 'empaque', 'cliente') AND u.active;

-- Etiquetas de las Listas para retiro: por courier con API, una lista y otra pendiente.
-- 48257769227 (BlueExpress, 2 bultos) queda lista para probar 1/2. La pendiente reintenta en 12 h,
-- así no se resuelve sola durante la demostración. Recíbelo es «Buscar en oficina».
INSERT INTO order_labels (order_id, company_id, warehouse, status, attempts, next_attempt_at, document_id, requested_by)
SELECT o.id, o.company_id, o.warehouse, v.status, 1,
       now() + CASE WHEN v.status = 'pending' THEN interval '12 hours' ELSE interval '0' END,
       (SELECT d.id FROM order_documents d WHERE d.order_id = o.id AND d.kind = 'etiqueta' ORDER BY d.id DESC LIMIT 1), 'seed'
FROM (VALUES ('48257769225', 'ready'), ('48257769226', 'pending'), ('48257769227', 'ready'), ('48257769228', 'pending')) AS v(ref, status)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Seguimiento del courier de las Entregadas (48257769231 queda sin seguimiento a propósito).
INSERT INTO tracking_events (order_id, provider, event_id, status_raw, description, occurred_at)
SELECT o.id, 'mercadoenvios', 'seed-' || o.id || '-' || v.n, v.status, v.descr, now() - v.ago
FROM (VALUES (1, 'picked_up', 'Retirado en bodega', interval '20 hours'), (2, 'in_transit', 'En tránsito a Santiago', interval '14 hours'),
             (3, 'out_for_delivery', 'En reparto', interval '3 hours')) AS v(n, status, descr, ago)
JOIN orders o ON o.external_ref = '48257769230' JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Registro histórico (Tarea 06): órdenes con más de 1 año sin cambiar de estado. Entran al
-- registro y salen de la bandeja. 48257769245 (entregada hace 2 meses) es el control: sigue en la bandeja.
-- Las cierra el Jefe de Operaciones demo (actor «user:{id} {nombre}», como la API) o el Sistema.
INSERT INTO orders (company_id, external_ref, channel, source, courier, status, prev_status, incident_kind, note,
                    recipient_name, recipient_phone, address_line, commune, region_code, dispatch_type, warehouse,
                    handed_over_at, created_at, updated_at)
SELECT c.id, v.ref, v.channel, v.source, v.courier, v.status, v.prev, v.kind, v.note,
       v.name, '+5691234' || right(v.ref, 4), v.addr, v.commune, 'RM', 'domicilio', 'principal',
       CASE WHEN v.status = 'handed_over' THEN now() - v.ago END, now() - v.ago - interval '2 days', now() - v.ago
FROM (VALUES
  ('76.100.001-2', '48257769242', 'mercadolibre', 'webhook', 'mercadoenvios', 'handed_over', NULL, NULL, NULL, 'Paula Núñez', 'Av. Grecia 1200', 'Ñuñoa', interval '14 months'),
  ('SEED-76.100.002-2', '48257769243', 'manual', 'manual', 'blueexpress', 'voided', 'validating', NULL, 'Sin stock: CB-2001 (faltan 3)', 'Rodrigo Vega', 'Gran Avenida 5400', 'San Miguel', interval '13 months'),
  ('SEED-76.100.003-3', '48257769244', 'shopify', 'webhook', 'starken', 'incident', 'pending', 'datos', 'Dirección sin número', 'Carla Fuentes', 'Los Leones 220', 'Providencia', interval '15 months'),
  ('76.100.001-2', '48257769245', 'mercadolibre', 'webhook', 'mercadoenvios', 'handed_over', NULL, NULL, NULL, 'Ignacio Lagos', 'Apoquindo 3000', 'Las Condes', interval '2 months')
) AS v(tax, ref, channel, source, courier, status, prev, kind, note, name, addr, commune, ago)
JOIN companies c ON c.tax_id = v.tax;

INSERT INTO order_items (order_id, sku, quantity)
SELECT o.id, v.sku, v.qty FROM (VALUES
  ('48257769242', 'AO-1001', 1), ('48257769243', 'CB-2001', 3), ('48257769244', 'TP-3002', 1), ('48257769245', 'AO-1002', 2)
) AS v(ref, sku, qty)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

INSERT INTO order_events (order_id, event_type, event, from_status, to_status, actor, reason, occurred_at)
SELECT o.id, v.et, v.ev, v.fr, v.tos,
       CASE WHEN v.jefe THEN COALESCE((SELECT 'user:' || u.id || ' ' || u.name FROM users u WHERE u.email = 'jefe@nexus.local'), 'Marco Rojas Pérez') ELSE 'Sistema' END,
       v.reason, CASE WHEN v.ev = 'create' THEN o.created_at ELSE o.updated_at END
FROM (VALUES
  ('48257769242', 'created', 'create', NULL, 'pending', false, NULL),
  ('48257769242', 'status_change', 'hand_over', 'ready_pickup', 'handed_over', true, 'Retiro confirmado'),
  ('48257769243', 'created', 'create', NULL, 'pending', false, NULL),
  ('48257769243', 'status_change', 'void', 'validating', 'voided', false, 'Sin stock: CB-2001 (faltan 3)'),
  ('48257769244', 'created', 'create', NULL, 'pending', false, NULL),
  ('48257769244', 'status_change', 'report_incident', 'pending', 'incident', true, 'Dirección sin número'),
  ('48257769245', 'created', 'create', NULL, 'pending', false, NULL),
  ('48257769245', 'status_change', 'hand_over', 'ready_pickup', 'handed_over', true, 'Retiro confirmado')
) AS v(ref, et, ev, fr, tos, jefe, reason)
JOIN orders o ON o.external_ref = v.ref JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- =============================================================================================
-- DEMOSTRACIÓN. Empresa principal: Andes Outdoor SpA. Órdenes 20001 a 20012, con
-- números fáciles de leer y fechas de hoy o de ayer; no reemplazan a las 482577692xx (las usan las e2e).
--   20001, 20002 Pendiente · 20003 En validación · 20004 Validada (sin ola)
--   20005, 20006 Preparada (20006 lleva 2 productos: sale en 2 bultos) · 20007 En empaque
--   20008, 20009 Lista para retiro, ambas Starken con etiqueta lista (20009 tiene 2 bultos)
--   20010 Incidencia (diferencia en empaque) · 20011, 20012 Entregada ayer (manifiesto Starken cerrado)
-- Además 30001 a 30003 para la Empresa Demo Uno (cliente1), para que su Home no salga en 0.
-- =============================================================================================
INSERT INTO orders (company_id, external_ref, channel, source, courier, status, prev_status, incident_kind, note, wave_id, wms_ref, courier_code,
                    recipient_name, recipient_phone, recipient_email, address_line, commune, region_code, dispatch_type, warehouse, created_at, updated_at)
SELECT c.id, v.ref, v.channel, v.source, v.courier, v.status, v.prev, v.kind, v.note, v.wave,
       CASE WHEN v.wave IS NOT NULL AND v.status NOT IN ('pending', 'validating', 'validated') THEN 'INV-' || v.ref END,
       CASE WHEN v.status IN ('ready_pickup', 'handed_over') THEN 'ST-' || v.ref END,
       v.name, '+5691234' || right(v.ref, 4), v.mail, v.addr, v.commune, 'RM', 'domicilio', 'principal', now() - v.age, now() - v.age
FROM (VALUES
  ('76.100.001-2', '20001', 'manual',       'manual',  'starken',       'pending',      NULL,      NULL, NULL, NULL,        'Sofía Herrera',   'sofia.herrera@correo.cl',   'Av. Apoquindo 4501',        'Las Condes',  interval '20 minutes'),
  ('76.100.001-2', '20002', 'mercadolibre', 'webhook', 'mercadoenvios', 'pending',      NULL,      NULL, NULL, NULL,        'Martín Araya',    'martin.araya@correo.cl',    'Av. Irarrázaval 2401',      'Ñuñoa',       interval '35 minutes'),
  ('76.100.001-2', '20003', 'manual',       'bulk',    'blueexpress',   'validating',   NULL,      NULL, NULL, NULL,        'Catalina Muñoz',  'catalina.munoz@correo.cl',  'Av. Providencia 2133',      'Providencia', interval '50 minutes'),
  ('76.100.001-2', '20004', 'manual',       'manual',  'starken',       'validated',    NULL,      NULL, NULL, NULL,        'Felipe Castro',   'felipe.castro@correo.cl',   'Av. Vitacura 2939',         'Vitacura',    interval '2 hours'),
  ('76.100.001-2', '20005', 'mercadolibre', 'webhook', 'blueexpress',   'picked',       NULL,      NULL, NULL, 'OLA-AO-05', 'Ignacio Torres',  'ignacio.torres@correo.cl',  'Gran Avenida 4820',         'San Miguel',  interval '4 hours'),
  ('76.100.001-2', '20006', 'manual',       'manual',  'starken',       'picked',       NULL,      NULL, NULL, 'OLA-AO-06', 'Josefa Vargas',   'josefa.vargas@correo.cl',   'Av. La Florida 9100',       'La Florida',  interval '4 hours 15 minutes'),
  ('76.100.001-2', '20007', 'manual',       'manual',  'starken',       'packing',      NULL,      NULL, NULL, 'OLA-AO-07', 'Renato Fuentes',  'renato.fuentes@correo.cl',  'Av. Pajaritos 3030',        'Maipú',       interval '5 hours'),
  ('76.100.001-2', '20008', 'manual',       'manual',  'starken',       'ready_pickup', NULL,      NULL, NULL, 'OLA-AO-08', 'Vicente Reyes',   'vicente.reyes@correo.cl',   'Av. Las Condes 7700',       'Las Condes',  interval '6 hours'),
  ('76.100.001-2', '20009', 'mercadolibre', 'webhook', 'starken',       'ready_pickup', NULL,      NULL, NULL, 'OLA-AO-09', 'Isidora Molina',  'isidora.molina@correo.cl',  'Av. Macul 3200',            'Macul',       interval '6 hours 20 minutes'),
  ('76.100.001-2', '20010', 'manual',       'manual',  'starken',       'incident',     'packing', 'diferencia_empaque', 'Falta 1 unidad de AO-1002 al verificar', 'OLA-AO-10', 'Emilia Paredes', 'emilia.paredes@correo.cl', 'Av. Recoleta 1450', 'Recoleta', interval '3 hours'),
  ('76.100.001-2', '20011', 'mercadolibre', 'webhook', 'starken',       'handed_over',  NULL,      NULL, NULL, 'OLA-AO-11', 'Agustín Pizarro', 'agustin.pizarro@correo.cl', 'Av. Ossa 655',              'La Reina',    interval '27 hours'),
  ('76.100.001-2', '20012', 'manual',       'manual',  'starken',       'handed_over',  NULL,      NULL, NULL, 'OLA-AO-12', 'Florencia Soto',  'florencia.soto@correo.cl',  'Av. Santa Rosa 2260',       'Santiago',    interval '28 hours'),
  ('11.111.111-1',      '30001', 'manual',       'manual',  'starken',       'pending',      NULL,      NULL, NULL, NULL,        'Daniela Campos',  'daniela.campos@correo.cl',  'Av. Matta 890',             'Santiago',    interval '30 minutes'),
  -- 30002 queda En validación: el simulador de Invas en desarrollo hace avanzar sola una orden «En preparación» de esta empresa.
  ('11.111.111-1',      '30002', 'manual',       'manual',  'blueexpress',   'validating',   NULL,      NULL, NULL, NULL,        'Cristóbal Lagos', 'cristobal.lagos@correo.cl', 'Av. Departamental 1500',    'San Joaquín', interval '45 minutes'),
  ('11.111.111-1',      '30003', 'manual',       'manual',  'starken',       'handed_over',  NULL,      NULL, NULL, 'OLA-DU-03', 'Paz Navarro',     'paz.navarro@correo.cl',     'Av. Tobalaba 4100',         'Providencia', interval '26 hours')
) AS v(tax, ref, channel, source, courier, status, prev, kind, note, wave, name, mail, addr, commune, age)
JOIN companies c ON c.tax_id = v.tax;

-- Órdenes de demostración de este bloque: se reutiliza en lo que sigue.
CREATE TEMP TABLE _demo_orders ON COMMIT DROP AS
  SELECT o.id, o.external_ref AS ref, o.status, o.company_id, o.warehouse, o.created_at, now() - o.created_at AS age
  FROM orders o JOIN companies c ON c.id = o.company_id
  WHERE (c.tax_id = '76.100.001-2' AND o.external_ref BETWEEN '20001' AND '20012' AND length(o.external_ref) = 5)
     OR (c.tax_id = '11.111.111-1' AND o.external_ref IN ('30001', '30002', '30003'));

INSERT INTO order_items (order_id, sku, quantity)
SELECT d.id, v.sku, v.qty FROM (VALUES
  ('20001', 'AO-1001', 1), ('20001', 'AO-1002', 2),
  ('20002', 'AO-1004', 1),
  ('20003', 'AO-1005', 1),
  ('20004', 'AO-1002', 2), ('20004', 'AO-1004', 1),
  ('20005', 'AO-1001', 1),
  ('20006', 'AO-1003', 1), ('20006', 'AO-1005', 1),
  ('20007', 'AO-1004', 2),
  ('20008', 'AO-1002', 1),
  ('20009', 'AO-1003', 1), ('20009', 'AO-1001', 1),
  ('20010', 'AO-1002', 2), ('20010', 'AO-1001', 1),
  ('20011', 'AO-1005', 1),
  ('20012', 'AO-1001', 1), ('20012', 'AO-1004', 1),
  ('30001', 'SKU-001', 2),
  ('30002', 'SKU-002', 1), ('30002', 'SKU-001', 1),
  ('30003', 'SKU-002', 3)
) AS v(ref, sku, qty)
JOIN _demo_orders d ON d.ref = v.ref;

-- Historial: cada orden recorre los pasos hasta su estado, repartidos entre su creación y ahora.
-- Los pasos manuales los firman el Jefe de Operaciones y Empaque demo («user:{id} {nombre}», como
-- la API), para que el Registro de acciones muestre el perfil de quien actuó.
WITH actors AS (
  SELECT COALESCE((SELECT 'user:' || id || ' ' || name FROM users WHERE email = 'jefe@nexus.local'), 'Marco Rojas Pérez') AS jefe,
         COALESCE((SELECT 'user:' || id || ' ' || name FROM users WHERE email = 'empaque@nexus.local'), 'Paola Pérez') AS empaque
), steps(n, et, ev, fr, tos, who, reason) AS (VALUES
  (1,  'created',        'create',           NULL,           'pending',      'Sistema', NULL),
  (2,  'status_change',  'start_validation', 'pending',      'validating',   'Sistema', NULL),
  (3,  'status_change',  'validate',         'validating',   'validated',    'Sistema', 'Stock disponible en Invas'),
  (4,  'wave_requested', 'assign_wave',      NULL,           NULL,           'jefe',    NULL),
  (5,  'status_change',  'wave_confirmed',   'validated',    'picking',      'Invas',   NULL),
  (6,  'status_change',  'pick_confirmed',   'picking',      'picked',       'Invas',   NULL),
  (7,  'status_change',  'start_packing',    'picked',       'packing',      'empaque', NULL),
  (8,  'packages',       'register',         NULL,           NULL,           'empaque', NULL),
  (9,  'print',          'label',            NULL,           NULL,           'empaque', NULL),
  (10, 'status_change',  'packed',           'packing',      'ready_pickup', 'empaque', NULL),
  (11, 'manifest',       'add',              NULL,           NULL,           'jefe',    NULL),
  (12, 'status_change',  'hand_over',        'ready_pickup', 'handed_over',  'jefe',    'Retiro confirmado')
), last(status, n) AS (VALUES
  ('pending', 1), ('validating', 2), ('validated', 3), ('picking', 5), ('picked', 6), ('packing', 8),
  ('incident', 8), ('ready_pickup', 10), ('handed_over', 12)
)
INSERT INTO order_events (order_id, event_type, event, from_status, to_status, actor, reason, occurred_at, company_id, warehouse)
SELECT d.id, s.et, s.ev, s.fr, s.tos,
       CASE s.who WHEN 'jefe' THEN a.jefe WHEN 'empaque' THEN a.empaque ELSE s.who END, s.reason,
       -- Entregadas: todo ocurre en las primeras 5 horas (se entregaron ayer). El resto, hasta hace 10 minutos.
       d.created_at + (CASE WHEN d.status = 'handed_over' THEN interval '5 hours' ELSE d.age - interval '10 minutes' END) * (s.n - 1) / GREATEST(l.n, 2),
       d.company_id, d.warehouse
FROM _demo_orders d JOIN last l ON l.status = d.status JOIN steps s ON s.n <= l.n CROSS JOIN actors a;

-- La incidencia de 20010 la reporta Empaque al verificar.
INSERT INTO order_events (order_id, event_type, event, from_status, to_status, actor, reason, occurred_at, company_id, warehouse)
SELECT d.id, 'status_change', 'incident', 'packing', 'incident',
       COALESCE((SELECT 'user:' || id || ' ' || name FROM users WHERE email = 'empaque@nexus.local'), 'Paola Pérez'),
       'Falta 1 unidad de AO-1002 al verificar', now() - interval '8 minutes', d.company_id, d.warehouse
FROM _demo_orders d WHERE d.ref = '20010';

-- La orden queda con la fecha de su último movimiento; las entregadas, con su hora de entrega.
UPDATE orders o SET updated_at = e.last_at, handed_over_at = CASE WHEN o.status = 'handed_over' THEN e.last_at END
FROM (SELECT order_id, max(occurred_at) AS last_at FROM order_events GROUP BY order_id) e
WHERE e.order_id = o.id AND o.id IN (SELECT id FROM _demo_orders);

-- Bultos (20009 lleva 2), etiquetas listas de las que esperan retiro y de las entregadas.
INSERT INTO order_packages (order_id, code, weight_kg, length_cm, width_cm, height_cm)
SELECT d.id, 'NX-' || d.id || '-' || v.n, 1.5 * v.n, 40, 30, 20 FROM (VALUES
  ('20007', 1), ('20008', 1), ('20009', 1), ('20009', 2), ('20010', 1), ('20011', 1), ('20012', 1), ('30003', 1)
) AS v(ref, n)
JOIN _demo_orders d ON d.ref = v.ref;

INSERT INTO order_documents (order_id, company_id, kind, filename, content_type, size_bytes, sha256, storage_key, uploaded_by)
SELECT d.id, d.company_id, 'etiqueta', 'EQT-' || d.id || '.pdf', 'application/pdf', 48213, md5(d.ref) || md5(d.ref || 'x'), 'seed/' || d.ref || '/etiqueta.pdf', 'seed'
FROM _demo_orders d WHERE d.ref IN ('20008', '20009', '20011', '20012', '30003');

INSERT INTO order_labels (order_id, company_id, warehouse, status, attempts, next_attempt_at, document_id, requested_by)
SELECT d.id, d.company_id, d.warehouse, 'ready', 1, now(),
       (SELECT doc.id FROM order_documents doc WHERE doc.order_id = d.id AND doc.kind = 'etiqueta' ORDER BY doc.id DESC LIMIT 1), 'seed'
FROM _demo_orders d WHERE d.ref IN ('20008', '20009');

-- Manifiesto Starken cerrado ayer con las dos entregadas de Andes Outdoor, y su seguimiento.
WITH m AS (
  INSERT INTO manifests (courier, status, created_by, created_at, closed_by, closed_at, picker_name, picker_id, vehicle_plate, notes)
  SELECT 'starken', 'closed', a.jefe, now() - interval '23 hours', a.jefe, now() - interval '22 hours', 'Rodrigo Saavedra', '16.345.678-9', 'KX-RT-42', 'SEED'
  FROM (SELECT COALESCE((SELECT 'user:' || id || ' ' || name FROM users WHERE email = 'jefe@nexus.local'), 'Marco Rojas Pérez') AS jefe) a
  RETURNING id
), l AS (
  INSERT INTO manifest_lines (manifest_id, order_id, status)
  SELECT m.id, d.id, 'delivered' FROM m, _demo_orders d WHERE d.ref IN ('20011', '20012')
  RETURNING manifest_id, order_id
)
INSERT INTO manifest_scans (manifest_id, package_id, scanned_by, scanned_at)
SELECT l.manifest_id, p.id, 'Marco Rojas Pérez', now() - interval '22 hours' FROM l JOIN order_packages p ON p.order_id = l.order_id;

INSERT INTO tracking_events (order_id, provider, event_id, status_raw, description, occurred_at)
SELECT d.id, 'starken', 'seed-' || d.id || '-' || v.n, v.status, v.descr, now() - v.ago
FROM (VALUES (1, 'picked_up', 'Retirado en bodega', interval '21 hours'), (2, 'in_transit', 'En tránsito a destino', interval '15 hours'),
             (3, 'out_for_delivery', 'En reparto', interval '2 hours')) AS v(n, status, descr, ago)
JOIN _demo_orders d ON d.ref = '20011';

-- Solicitudes de Andes Outdoor, pedidas por Camila Rojas: 1 pendiente de perfil nuevo (para
-- Administración clientes › Solicitudes), 1 aprobada (creó el perfil de María Rojas) y 1 rechazada.
WITH c AS (SELECT id FROM companies WHERE tax_id = '76.100.001-2'),
     cli AS (SELECT id FROM users WHERE email = 'camila.rojas@andesoutdoor.cl'),
     adm AS (SELECT id FROM users WHERE email = 'admin@nexus.local')
INSERT INTO profile_requests (company_id, kind, profile_name, profile_email, profile_phone, profile_job_title, reason,
                              status, requested_by, requested_at, reviewed_by, reviewed_at, rejection_reason, created_user_id)
SELECT c.id, 'new_profile', v.name, v.email, v.phone, v.job, v.reason, v.status, cli.id, now() - v.ago,
       CASE WHEN v.status <> 'pending' THEN adm.id END, CASE WHEN v.status <> 'pending' THEN now() - v.ago + interval '2 hours' END,
       v.rejection, CASE WHEN v.status = 'approved' THEN (SELECT id FROM users WHERE email = v.email) END
FROM c, cli, adm, (VALUES
  ('Diego Fuentes', 'diego.fuentes@andesoutdoor.cl', '+56 9 7777 0202', 'Encargado de despacho', 'Se suma al equipo de despacho para la temporada alta', 'pending',  interval '40 minutes', NULL),
  ('María Rojas',   'maria.rojas@andesoutdoor.cl',   '+56 9 2345 6789', 'Ventas',                'Nueva ejecutiva de ventas',                            'approved', interval '4 days',     NULL),
  ('Tomás Vidal',   'tomas.vidal@andesoutdoor.cl',   NULL,              NULL,                    'Apoyo temporal en bodega',                             'rejected', interval '6 days',     'Falta indicar el cargo y un teléfono de contacto')
) AS v(name, email, phone, job, reason, status, ago, rejection);

-- Eventos y avisos guardan la empresa y la bodega de la orden.
UPDATE order_events e SET company_id = o.company_id, warehouse = o.warehouse
FROM orders o JOIN companies c ON c.id = o.company_id
WHERE o.id = e.order_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001);

-- Órdenes «En empaque»: las tiene el primer usuario activo de Empaque (si no hay, el primer admin).
UPDATE orders o
SET claimed_by = (SELECT u.id FROM users u WHERE u.active AND u.role IN ('empaque', 'admin')
                  ORDER BY u.role = 'empaque' DESC, u.id LIMIT 1),
    claimed_at = o.created_at + interval '10 minutes'
FROM companies c
WHERE c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001) AND o.status = 'packing';

COMMIT;

-- Resumen
SELECT o.status, count(*) FROM orders o JOIN companies c ON c.id = o.company_id AND (c.tax_id LIKE 'SEED-%' OR c.id = 900001) GROUP BY o.status ORDER BY 1;