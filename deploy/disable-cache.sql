-- PrestaShop 8.2.8 performance cache configuration
-- To re-enable cache, run deploy/enable-cache.sql.
-- Note: Run this in the PrestaShop container afterwards:
-- docker exec <prestashop_container_id> sh -c "rm -rf /var/www/html/var/cache/prod/*"

-- Smarty template compilation and cache
UPDATE ps_configuration SET value = '0', date_upd = NOW() WHERE name = 'PS_SMARTY_CACHE';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_SMARTY_CACHE', '0', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_SMARTY_CACHE');

UPDATE ps_configuration SET value = '1', date_upd = NOW() WHERE name = 'PS_SMARTY_FORCE_COMPILE';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_SMARTY_FORCE_COMPILE', '1', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_SMARTY_FORCE_COMPILE');

UPDATE ps_configuration SET value = '0', date_upd = NOW() WHERE name = 'PS_SMARTY_CONSOLE';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_SMARTY_CONSOLE', '0', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_SMARTY_CONSOLE');

-- CCC for theme CSS and JS + browser cache headers
UPDATE ps_configuration SET value = '0', date_upd = NOW() WHERE name = 'PS_CSS_THEME_CACHE';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_CSS_THEME_CACHE', '0', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_CSS_THEME_CACHE');

UPDATE ps_configuration SET value = '0', date_upd = NOW() WHERE name = 'PS_JS_THEME_CACHE';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_JS_THEME_CACHE', '0', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_JS_THEME_CACHE');

UPDATE ps_configuration SET value = '0', date_upd = NOW() WHERE name = 'PS_HTACCESS_CACHE_CONTROL';
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_HTACCESS_CACHE_CONTROL', '0', NOW(), NOW()
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_HTACCESS_CACHE_CONTROL');
