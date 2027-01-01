<?php
if (!defined('_PS_VERSION_')) {
    exit;
}

class DomitekCookies extends Module
{
    public function __construct()
    {
        $this->name = 'domitekcookies';
        $this->tab = 'front_office_features';
        $this->version = '1.2.0';
        $this->author = 'Domitek';
        $this->need_instance = 0;
        $this->bootstrap = true;

        parent::__construct();

        $this->displayName = $this->l('Domitek Cookie Banner & GA4');
        $this->description = $this->l('Baner zgody zgodny z Google Consent Mode v2 oraz integracja zdarzeń e-commerce GA4 w sklepie Domitek.');
        $this->ps_versions_compliancy = ['min' => '1.7.0.0', 'max' => _PS_VERSION_];
    }

    public function install()
    {
        return parent::install()
            && $this->registerHook('displayBeforeBodyClosingTag')
            && $this->registerHook('displayHeader');
    }

    public function uninstall()
    {
        return parent::uninstall();
    }

    /**
     * Read GA4 Measurement ID from environment variable or PrestaShop configuration.
     */
    private function getGa4MeasurementId()
    {
        $envId = getenv('GA4_MEASUREMENT_ID');
        $raw = ($envId !== false && trim($envId) !== '')
            ? trim($envId)
            : trim((string) Configuration::get('DOMITEK_GA4_MEASUREMENT_ID'));

        if ($raw !== '' && preg_match('/^G-[A-Z0-9]+$/i', $raw)) {
            return strtoupper($raw);
        }

        return '';
    }

    /**
     * Detect automated E2E test accounts (e2e-*@example.test) so they do not pollute GA4 reports.
     */
    private function isTestTraffic()
    {
        if (!isset($this->context->customer) || !$this->context->customer->isLogged()) {
            return false;
        }

        $email = Tools::strtolower((string) $this->context->customer->email);
        return (bool) preg_match('/@example\.test$/', $email);
    }

    private function getCurrencyCode()
    {
        if (isset($this->context->currency) && !empty($this->context->currency->iso_code)) {
            return (string) $this->context->currency->iso_code;
        }

        return 'PLN';
    }

    /**
     * Build server-side GA4 ecommerce event payload for the current page.
     */
    private function buildPageEcommerceEvent()
    {
        $controller = isset($this->context->controller) ? $this->context->controller->php_self : '';
        $currency = $this->getCurrencyCode();

        if ($controller === 'product') {
            $productId = (int) Tools::getValue('id_product');
            if ($productId <= 0) {
                return null;
            }
            $product = new Product($productId, true, (int) $this->context->language->id);
            if (!Validate::isLoadedObject($product)) {
                return null;
            }
            $price = (float) Product::getPriceStatic($productId, true);
            $categoryName = '';
            if ((int) $product->id_category_default > 0) {
                $cat = new Category((int) $product->id_category_default, (int) $this->context->language->id);
                if (Validate::isLoadedObject($cat)) {
                    $categoryName = (string) $cat->name;
                }
            }

            return [
                'name' => 'view_item',
                'params' => [
                    'currency' => $currency,
                    'value' => round($price, 2),
                    'items' => [[
                        'item_id' => (string) ($product->reference ?: $productId),
                        'item_name' => (string) $product->name,
                        'item_category' => $categoryName,
                        'price' => round($price, 2),
                        'quantity' => 1,
                    ]],
                ],
            ];
        }

        if ($controller === 'order') {
            if (!isset($this->context->cart) || !Validate::isLoadedObject($this->context->cart)) {
                return null;
            }
            $cartProducts = $this->context->cart->getProducts();
            if (empty($cartProducts)) {
                return null;
            }
            $items = [];
            $total = 0.0;
            foreach ($cartProducts as $p) {
                $qty = (int) ($p['cart_quantity'] ?? 1);
                $price = (float) ($p['price_wt'] ?? $p['price'] ?? 0);
                $total += $price * $qty;
                $items[] = [
                    'item_id' => (string) (!empty($p['reference']) ? $p['reference'] : $p['id_product']),
                    'item_name' => (string) ($p['name'] ?? ''),
                    'item_category' => (string) ($p['category'] ?? ''),
                    'price' => round($price, 2),
                    'quantity' => $qty,
                ];
            }

            return [
                'name' => 'begin_checkout',
                'params' => [
                    'currency' => $currency,
                    'value' => round($total, 2),
                    'items' => $items,
                ],
            ];
        }

        if ($controller === 'order-confirmation' || $controller === 'orderconfirmation') {
            $orderId = (int) Tools::getValue('id_order');
            if ($orderId <= 0) {
                return null;
            }
            $order = new Order($orderId);
            if (!Validate::isLoadedObject($order)) {
                return null;
            }
            // Only emit purchase for the customer who owns the order.
            if (isset($this->context->customer) && (int) $order->id_customer !== (int) $this->context->customer->id) {
                return null;
            }
            $orderProducts = $order->getProducts();
            $items = [];
            foreach ($orderProducts as $p) {
                $items[] = [
                    'item_id' => (string) (!empty($p['product_reference']) ? $p['product_reference'] : $p['product_id']),
                    'item_name' => (string) ($p['product_name'] ?? ''),
                    'price' => round((float) ($p['unit_price_tax_incl'] ?? 0), 2),
                    'quantity' => (int) ($p['product_quantity'] ?? 1),
                ];
            }

            return [
                'name' => 'purchase',
                'params' => [
                    'transaction_id' => (string) $order->reference,
                    'currency' => $currency,
                    'value' => round((float) $order->total_paid_tax_incl, 2),
                    'shipping' => round((float) $order->total_shipping_tax_incl, 2),
                    'items' => $items,
                ],
            ];
        }

        return null;
    }

    public function hookDisplayHeader($params)
    {
        $output = $this->display(__FILE__, 'views/templates/hook/consent-head.tpl');

        $measurementId = $this->getGa4MeasurementId();
        if ($measurementId !== '' && !$this->isTestTraffic()) {
            $debugMode = (Tools::getValue('ga4_debug') === '1') || (getenv('GA4_DEBUG_MODE') === '1');
            $this->context->smarty->assign([
                'domitek_ga4_id' => $measurementId,
                'domitek_ga4_debug' => $debugMode,
            ]);
            $output .= $this->display(__FILE__, 'views/templates/hook/ga4-head.tpl');
        }

        return $output;
    }

    public function hookDisplayBeforeBodyClosingTag($params)
    {
        $cmsLink = $this->context->link->getCMSLink(2); // ID 2: Polityka prywatnosci
        $this->context->smarty->assign([
            'domitek_privacy_link' => $cmsLink,
        ]);

        $output = $this->display(__FILE__, 'views/templates/hook/banner.tpl');

        $measurementId = $this->getGa4MeasurementId();
        if ($measurementId !== '' && !$this->isTestTraffic()) {
            $event = $this->buildPageEcommerceEvent();
            $this->context->smarty->assign([
                'domitek_ga4_currency' => $this->getCurrencyCode(),
                'domitek_ga4_page_event_json' => $event ? json_encode($event, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) : '',
            ]);
            $output .= $this->display(__FILE__, 'views/templates/hook/ga4-events.tpl');
        }

        return $output;
    }
}
