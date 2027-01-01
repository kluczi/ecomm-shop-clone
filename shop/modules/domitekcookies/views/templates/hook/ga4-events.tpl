{* GA4 ecommerce events: view_item, begin_checkout, purchase (server-prepared) + add_to_cart (client-side) *}
<script>
(function() {
    if (typeof window.gtag !== "function") {
        return;
    }

    var defaultCurrency = "{$domitek_ga4_currency|escape:'javascript'}";

    // 1. Emit server-prepared page event (view_item, begin_checkout, or purchase).
    var pageEvent = {if $domitek_ga4_page_event_json}{$domitek_ga4_page_event_json nofilter}{else}null{/if};
    if (pageEvent && pageEvent.name && pageEvent.params) {
        if (pageEvent.name === "purchase" && pageEvent.params.transaction_id) {
            var dedupKey = "domitek_ga4_tx_" + pageEvent.params.transaction_id;
            try {
                if (window.sessionStorage.getItem(dedupKey) === "1") {
                    pageEvent = null;
                } else {
                    window.sessionStorage.setItem(dedupKey, "1");
                }
            } catch (err) {
                // Ignore storage errors and emit once for current render.
            }
        }
        if (pageEvent) {
            window.gtag("event", pageEvent.name, pageEvent.params);
        }
    }

    // 2. Emit add_to_cart when PrestaShop updates the cart.
    if (window.prestashop && typeof window.prestashop.on === "function") {
        window.prestashop.on("updateCart", function(event) {
            try {
                if (!event || !event.reason || event.reason.linkAction !== "add-to-cart") {
                    return;
                }
                var resp = event.resp || {};
                var cartProducts = (resp.cart && Array.isArray(resp.cart.products)) ? resp.cart.products : [];
                var targetId = String(event.reason.idProduct || "");
                var added = null;

                for (var i = 0; i < cartProducts.length; i++) {
                    if (String(cartProducts[i].id_product) === targetId) {
                        added = cartProducts[i];
                        break;
                    }
                }

                var price = 0;
                var itemName = "";
                var itemId = targetId;
                var qty = 1;

                if (added) {
                    price = parseFloat(added.price_amount || added.price_wt || 0) || 0;
                    itemName = added.name || "";
                    itemId = added.reference || targetId;
                    qty = event.reason.quantity ? (parseInt(event.reason.quantity, 10) || 1) : 1;
                }

                window.gtag("event", "add_to_cart", {
                    currency: defaultCurrency,
                    value: Math.round(price * qty * 100) / 100,
                    items: [{
                        item_id: String(itemId),
                        item_name: String(itemName),
                        price: Math.round(price * 100) / 100,
                        quantity: qty
                    }]
                });
            } catch (err) {
                // Keep storefront free of uncaught console errors.
            }
        });
    }
})();
</script>
