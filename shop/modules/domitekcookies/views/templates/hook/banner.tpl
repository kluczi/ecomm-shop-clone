<div id="domitek-cookie-banner" role="dialog" aria-modal="false" aria-label="Zgoda na pliki cookies" style="display: none; position: fixed; bottom: 0; left: 0; right: 0; background: rgba(34, 34, 34, 0.96); color: #fff; padding: 16px 24px; z-index: 999999; align-items: center; justify-content: space-between; gap: 16px; flex-wrap: wrap; font-size: 14px; box-shadow: 0 -4px 15px rgba(0,0,0,0.25); font-family: sans-serif;">
    <div style="flex: 1 1 320px; line-height: 1.5;">
        Sklep internetowy <strong>Domitek</strong> wykorzystuje niezbędne pliki cookies do poprawnego działania serwisu. Za Twoją zgodą używamy również cookies analitycznych (Google Analytics 4), które pomagają nam ulepszać sklep. Więcej informacji znajdziesz w naszej <a href="{$domitek_privacy_link|escape:'html':'UTF-8'}" style="color: #2fb5d2; text-decoration: underline; font-weight: 500;">Polityce prywatności</a>.
    </div>
    <div style="display: flex; align-items: center; gap: 10px; flex-shrink: 0;">
        <button id="domitek-cookie-reject" type="button" style="background: transparent; color: #fff; border: 1px solid #bbb; padding: 10px 20px; border-radius: 4px; font-weight: bold; cursor: pointer; white-space: nowrap; font-size: 14px;">Odrzucam</button>
        <button id="domitek-cookie-accept" type="button" style="background: #2fb5d2; color: #fff; border: none; padding: 10px 22px; border-radius: 4px; font-weight: bold; cursor: pointer; white-space: nowrap; font-size: 14px;">Akceptuję</button>
    </div>
</div>

<button id="domitek-cookie-reopen" type="button" aria-label="Zmień ustawienia plików cookies" style="display: none; position: fixed; bottom: 12px; left: 12px; z-index: 999998; background: rgba(34, 34, 34, 0.88); color: #fff; border: 1px solid rgba(255,255,255,0.25); border-radius: 20px; padding: 6px 12px; font-size: 12px; font-family: sans-serif; cursor: pointer; box-shadow: 0 2px 8px rgba(0,0,0,0.2);">Ustawienia cookies</button>

<script>
document.addEventListener("DOMContentLoaded", function() {
    var banner = document.getElementById("domitek-cookie-banner");
    var reopenBtn = document.getElementById("domitek-cookie-reopen");
    var acceptBtn = document.getElementById("domitek-cookie-accept");
    var rejectBtn = document.getElementById("domitek-cookie-reject");
    if (!banner || !window.domitekCookieConsent) return;

    function showBanner() {
        banner.style.display = "flex";
        if (reopenBtn) reopenBtn.style.display = "none";
    }

    function hideBanner() {
        banner.style.display = "none";
        if (reopenBtn) reopenBtn.style.display = "inline-block";
    }

    var current = window.domitekCookieConsent.get();
    if (current === "granted" || current === "denied") {
        hideBanner();
    } else {
        showBanner();
    }

    if (acceptBtn) {
        acceptBtn.addEventListener("click", function() {
            window.domitekCookieConsent.set("granted");
            hideBanner();
        });
    }

    if (rejectBtn) {
        rejectBtn.addEventListener("click", function() {
            window.domitekCookieConsent.set("denied");
            hideBanner();
        });
    }

    if (reopenBtn) {
        reopenBtn.addEventListener("click", function() {
            showBanner();
        });
    }
});
</script>
