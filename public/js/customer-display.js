/* ==========================================================================
   Customer display — live polling
   Vanilla JS so the customer-facing screen has no jQuery dependency.
   ========================================================================== */
(function () {
    'use strict';

    var cfg = window.CD_CONFIG || {};
    var dataUrl = cfg.dataUrl;
    if (!dataUrl) {
        return;
    }

    var currentLanguage = cfg.languageCode;
    var pollInterval = cfg.pollInterval || 1000;
    var timer = null;
    var statusEl = null;

    function el(id) {
        return document.getElementById(id);
    }

    function setText(id, text) {
        var node = el(id);
        if (node) {
            node.textContent = text;
        }
    }

    function setVisible(id, visible) {
        var node = el(id);
        if (node) {
            node.style.display = visible ? '' : 'none';
        }
    }

    function numeric(value) {
        var n = parseFloat(String(value == null ? '' : value).replace(/[^0-9.\-]/g, ''));
        return isNaN(n) ? 0 : n;
    }

    function setStatus(text) {
        if (statusEl) {
            statusEl.textContent = text;
        }
    }

    function renderItems(items) {
        var wrap = el('cd-items');
        if (!wrap) {
            return;
        }

        wrap.innerHTML = '';

        items.forEach(function (item) {
            var row = document.createElement('div');
            row.className = 'cd-item-row';

            var name = document.createElement('span');
            name.className = 'cd-item-name';
            name.textContent = item.name || '';

            var qty = document.createElement('span');
            qty.className = 'cd-item-qty bidi';
            qty.textContent = item.quantity;

            var price = document.createElement('span');
            price.className = 'cd-item-price bidi';
            price.textContent = item.unit_price;

            var total = document.createElement('span');
            total.className = 'cd-item-total bidi';
            total.textContent = item.total;

            row.appendChild(name);
            row.appendChild(qty);
            row.appendChild(price);
            row.appendChild(total);
            wrap.appendChild(row);
        });

        setVisible('cd-empty', items.length === 0);
    }

    function renderTaxes(taxes) {
        var wrap = el('cd-taxes');
        if (!wrap) {
            return;
        }

        wrap.innerHTML = '';

        taxes.forEach(function (tax) {
            var row = document.createElement('div');
            row.className = 'cd-total-row';

            var label = document.createElement('span');
            label.className = 'cd-total-label';
            label.textContent = tax.label;

            var value = document.createElement('span');
            value.className = 'cd-total-value bidi';
            value.textContent = tax.amount;

            row.appendChild(label);
            row.appendChild(value);
            wrap.appendChild(row);
        });
    }

    function render(data) {
        if (data.language_code && data.language_code !== currentLanguage) {
            // Language switched elsewhere — reload so RTL/fonts/labels update.
            window.location.reload();
            return;
        }

        setText('cd-item-count', String(data.item_count || 0));
        renderItems(data.items || []);
        renderTaxes(data.taxes || []);

        setText('cd-subtotal', data.subtotal);
        setText('cd-discount', data.discount);
        setVisible('cd-discount-row', numeric(data.discount) > 0);

        setText('cd-payments-total', data.payments_total);
        setVisible('cd-payments-row', (data.payments || []).length > 0);

        var grand = el('cd-grand');
        if (grand) {
            var due = numeric(data.amount_due);
            var change = numeric(data.change_due);

            grand.classList.remove('cd-grand-due');
            grand.classList.remove('cd-grand-change');

            if (change > 0.004) {
                setText('cd-grand-label', data.labels.change_due);
                setText('cd-grand-value', data.change_due);
                grand.classList.add('cd-grand-change');
            } else if (due > 0.004) {
                setText('cd-grand-label', data.labels.total_due);
                setText('cd-grand-value', data.amount_due);
                grand.classList.add('cd-grand-due');
            } else {
                setText('cd-grand-label', data.labels.total);
                setText('cd-grand-value', data.total);
            }
        }
    }

    function poll() {
        fetch(dataUrl, {
            method: 'GET',
            headers: { 'X-Requested-With': 'XMLHttpRequest' },
            cache: 'no-store',
            credentials: 'same-origin'
        })
            .then(function (response) {
                if (response.status === 401) {
                    setStatus('SESSION EXPIRED');
                    return null;
                }
                if (!response.ok) {
                    throw new Error('HTTP ' + response.status);
                }
                return response.json();
            })
            .then(function (data) {
                if (data) {
                    render(data);
                    setStatus('LIVE');
                }
            })
            .catch(function () {
                setStatus('RECONNECTING');
            });
    }

    document.addEventListener('DOMContentLoaded', function () {
        statusEl = el('cd-status-text');
        poll();
        timer = window.setInterval(poll, pollInterval);

        document.addEventListener('visibilitychange', function () {
            if (document.visibilityState === 'visible') {
                poll();
            }
        });
    });
})();
