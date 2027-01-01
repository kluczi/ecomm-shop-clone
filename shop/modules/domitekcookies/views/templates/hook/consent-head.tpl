{* Google Consent Mode v2 initialization — must run in <head> before any Google tags *}
<script>
(function() {
    var STORAGE_KEY = "domitek_cookie_consent";

    window.dataLayer = window.dataLayer || [];
    window.gtag = window.gtag || function() {
        window.dataLayer.push(arguments);
    };

    function buildConsentState(state) {
        return {
            ad_storage: state,
            ad_user_data: state,
            ad_personalization: state,
            analytics_storage: state
        };
    }

    function readStoredConsent() {
        try {
            var value = window.localStorage.getItem(STORAGE_KEY);
            // Map legacy Stage 1 value ("accepted") to Consent Mode v2 "granted".
            if (value === "accepted" || value === "granted") {
                return "granted";
            }
            if (value === "denied") {
                return "denied";
            }
        } catch (err) {
            return null;
        }
        return null;
    }

    // Default state: block all analytics and ad storage cookies until explicit consent.
    window.gtag("consent", "default", {
        ad_storage: "denied",
        ad_user_data: "denied",
        ad_personalization: "denied",
        analytics_storage: "denied",
        wait_for_update: 500
    });
    window.gtag("set", "ads_data_redaction", true);
    window.gtag("set", "url_passthrough", false);

    // Apply previously saved choice immediately for returning visitors.
    var savedConsent = readStoredConsent();
    if (savedConsent === "granted") {
        window.gtag("consent", "update", buildConsentState("granted"));
    }

    window.domitekCookieConsent = {
        storageKey: STORAGE_KEY,
        get: readStoredConsent,
        set: function(state) {
            var normalized = state === "granted" ? "granted" : "denied";
            try {
                window.localStorage.setItem(STORAGE_KEY, normalized);
            } catch (err) {
                // Ignore storage errors (e.g., restricted browsing mode).
            }
            window.gtag("consent", "update", buildConsentState(normalized));
            window.dispatchEvent(new CustomEvent("domitek:consent-changed", {
                detail: { status: normalized }
            }));
            return normalized;
        },
        reset: function() {
            try {
                window.localStorage.removeItem(STORAGE_KEY);
            } catch (err) {
                // Ignore storage errors.
            }
            window.gtag("consent", "update", buildConsentState("denied"));
            window.dispatchEvent(new CustomEvent("domitek:consent-changed", {
                detail: { status: null }
            }));
        }
    };
})();
</script>
