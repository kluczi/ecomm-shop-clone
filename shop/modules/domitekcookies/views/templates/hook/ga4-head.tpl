{* Google Analytics 4 loader — rendered after Consent Mode v2 default state in <head> *}
<script async src="https://www.googletagmanager.com/gtag/js?id={$domitek_ga4_id|escape:'url'}"></script>
<script>
window.dataLayer = window.dataLayer || [];
window.gtag = window.gtag || function() {
    window.dataLayer.push(arguments);
};
window.gtag("js", new Date());
window.gtag("config", "{$domitek_ga4_id|escape:'javascript'}"{if $domitek_ga4_debug}, { debug_mode: true }{/if});
</script>
