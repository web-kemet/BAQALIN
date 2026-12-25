/* ==========================================================================
   OSPOS Modern POS UI helpers
   - Notyf toasts (non-blocking, never steal scanner focus)
   - SweetAlert2 confirmation prompts
   - Quantity steppers
   - Colour-coded quick payment buttons
   - Barcode-scanner focus management (#item)
   Loaded globally, but every feature is guarded so it is a no-op on pages
   that do not contain the POS register.
   ========================================================================== */
(function () {
    'use strict';

    if (typeof window.jQuery === 'undefined') {
        return;
    }

    var $ = window.jQuery;

    /* ----------------------------------------------------------------------
     * Notyf toast helper
     * -------------------------------------------------------------------- */
    function setupNotyf() {
        if (typeof Notyf === 'undefined') {
            return null;
        }

        var isRtl = (document.documentElement.getAttribute('dir') === 'rtl');

        var notyf = new Notyf({
            duration: 2600,
            ripple: false,
            dismissible: true,
            position: isRtl ? { x: 'left', y: 'top' } : { x: 'right', y: 'top' },
            types: [
                { type: 'success', className: 'notyf__toast--success', icon: false },
                { type: 'danger', className: 'notyf__toast--error', icon: false },
                { type: 'warning', className: 'notyf__toast--warning', icon: false },
                { type: 'info', className: 'notyf__toast--info', icon: false }
            ]
        });

        window.POS_TOAST = function (message, type) {
            if (!message) {
                return;
            }
            var variant = 'success';
            if (type === 'danger' || type === 'error') {
                variant = 'danger';
            } else if (type === 'warning') {
                variant = 'warning';
            } else if (type === 'info') {
                variant = 'info';
            }
            notyf.open({ type: variant, message: String(message) });
        };

        return notyf;
    }

    /* ----------------------------------------------------------------------
     * Scanner focus management
     * -------------------------------------------------------------------- */
    function refocusScanner() {
        var $item = $('#item');
        if (!$item.length) {
            return;
        }

        // Never yank the keyboard away from a text field the cashier is typing in.
        var active = document.activeElement;
        if (active && active !== document.body && /^(INPUT|TEXTAREA|SELECT)$/.test(active.tagName)) {
            return;
        }

        $item.trigger('focus').trigger('select');
    }

    window.POS_REFOCUS = refocusScanner;

    /* ----------------------------------------------------------------------
     * Bootstrap SweetAlert2 confirmation helper
     * -------------------------------------------------------------------- */
    function confirmDialog(title, text, confirmLabel, cancelLabel, danger) {
        if (typeof Swal === 'undefined') {
            return window.confirm(title + '\n\n' + text);
        }

        return Swal.fire({
            title: title,
            text: text || '',
            icon: danger ? 'warning' : 'question',
            showCancelButton: true,
            confirmButtonText: confirmLabel || 'OK',
            cancelButtonText: cancelLabel || 'Cancel',
            reverseButtons: true,
            focusCancel: true
        }).then(function (result) {
            return result.isConfirmed;
        });
    }

    /* ----------------------------------------------------------------------
     * Wiring
     * -------------------------------------------------------------------- */
    $(document).ready(function () {
        setupNotyf();

        // Surface existing bootstrap-notify messages through Notyf as well.
        if ($.notify) {
            var coreNotify = $.notify;
            $.notify = function (content, options) {
                var message = (typeof content === 'object' && content !== null) ? content.message : content;
                var type = (options && options.type) ||
                    ((typeof content === 'object' && content !== null) ? content.type : 'success');
                window.POS_TOAST(message, type);
                return coreNotify.apply(this, arguments);
            };
        }

        // Language-switch feedback rendered by header.php after the reload.
        if (window.POS_LANGUAGE_SWITCHED) {
            window.POS_TOAST(window.POS_LANGUAGE_SWITCHED, 'success');
            window.POS_LANGUAGE_SWITCHED = undefined;
        }

        var $item = $('#item');

        /* ----- Quantity steppers -------------------------------------- */
        $(document).on('click', '.pos-qty-btn', function (event) {
            event.preventDefault();
            event.stopPropagation();

            var $btn = $(this);
            var $input = $btn.siblings('input[name="quantity"]').first();
            if (!$input.length) {
                return;
            }

            var step = parseFloat($input.attr('step')) || 1;
            var current = parseFloat($input.val());
            if (isNaN(current)) {
                current = 0;
            }

            var next = $btn.hasClass('pos-qty-plus') ? current + step : current - step;
            var min = parseFloat($input.attr('min'));
            if (!isNaN(min) && next < min) {
                next = min;
            }
            if (next < 0) {
                next = 0;
            }

            // Keep the same decimal precision the field already uses.
            var decimals = ($input.val().split('.')[1] || '').length;
            $input.val(next.toFixed(decimals)).trigger('change');
            refocusScanner();
        });

        /* ----- Refocus the scanner after non-modal actions ------------ */
        $(document).on('click', '.pos-icon-btn, #add_payment_button, #suspend_sale_button, #new_item_button', function () {
            refocusScanner();
        });

        /* ----- Modal close returns focus to the scanner -------------- */
        $(document).on('hidden.bs.modal', function () {
            refocusScanner();
        });

        /* ----- Cancel-sale confirmation via SweetAlert2 ---------------- */
        $(document).on('click', '#cancel_sale_button', function (event) {
            var $btn = $(this);
            var cancelUrl = $btn.attr('data-cancel-url');
            if (!cancelUrl) {
                return; // fall back to the original browser confirm()
            }

            event.preventDefault();
            event.stopImmediatePropagation();

            var title = $btn.attr('data-confirm-title') || 'Cancel sale';
            var text = $btn.attr('data-confirm-text') || '';

            confirmDialog(title, text, 'Yes, cancel it', 'Keep sale', true).then(function (confirmed) {
                if (!confirmed) {
                    refocusScanner();
                    return;
                }
                $('#buttons_form').attr('action', cancelUrl);
                $('#buttons_form').trigger('submit');
            });
            return false;
        });

        /* ----- Initial focus ------------------------------------------ */
        if ($item.length) {
            $item.trigger('focus').trigger('select');
        }
    });
})();
