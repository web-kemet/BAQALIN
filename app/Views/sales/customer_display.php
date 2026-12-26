<?php
/**
 * Real-time customer-facing display.
 *
 * @var string $company
 * @var string $logo
 * @var string $address
 * @var string $phone
 * @var string $language_code
 * @var bool $is_rtl
 * @var array $items
 * @var int $item_count
 * @var string $subtotal
 * @var string $prediscount_subtotal
 * @var string $discount
 * @var array $taxes
 * @var string $total
 * @var array $payments
 * @var string $payments_total
 * @var string $amount_due
 * @var string $change_due
 * @var array $labels
 */

$dir = $is_rtl ? 'rtl' : 'ltr';
$cd_language_options = [
    'en'    => 'EN',
    'tr'    => 'TR',
    'ar-LB' => 'AR',
];
?>

<!doctype html>
<html lang="<?= esc($language_code) ?>" dir="<?= esc($dir) ?>">

<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <base href="<?= base_url() ?>">
    <title><?= esc($company) ?> | <?= esc($labels['title']) ?></title>
    <meta name="robots" content="noindex, nofollow">
    <link rel="shortcut icon" type="image/x-icon" href="images/favicon.ico">

    <!-- Locally vendored UI stack (100% offline, no CDN) -->
    <link rel="stylesheet" href="assets/vendor/tabler-icons/tabler-icons.css">
    <link rel="stylesheet" href="assets/vendor/fonts/inter/inter.css">
    <link rel="stylesheet" href="assets/vendor/fonts/cairo/cairo.css">
    <?php if ($is_rtl) : ?>
        <link rel="stylesheet" href="css/custom-pos-rtl.css">
    <?php else : ?>
        <link rel="stylesheet" href="css/custom-pos.css">
    <?php endif; ?>

    <script>
        window.CD_CONFIG = {
            dataUrl: <?= json_encode(site_url('sales/customer_display_data'), JSON_UNESCAPED_SLASHES) ?>,
            languageCode: <?= json_encode($language_code, JSON_UNESCAPED_UNICODE) ?>,
            isRtl: <?= $is_rtl ? 'true' : 'false' ?>,
            pollInterval: 1000
        };
    </script>
</head>

<body class="cd-body">
    <div class="cd-shell">
        <!-- Live receipt list -->
        <main class="cd-main">
            <div class="cd-side-title">
                <?= esc($labels['items']) ?> · <span id="cd-item-count" class="bidi"><?= (int) $item_count ?></span>
            </div>

            <div class="cd-items">
                <div class="cd-items-head">
                    <span class="cd-item-name"><?= esc($labels['item']) ?></span>
                    <span class="cd-item-qty"><?= esc($labels['quantity']) ?></span>
                    <span class="cd-item-price"><?= esc($labels['unit_price']) ?></span>
                    <span class="cd-item-total"><?= esc($labels['total']) ?></span>
                </div>

                <div id="cd-items">
                    <?php foreach ($items as $item): ?>
                        <div class="cd-item-row">
                            <span class="cd-item-name"><?= esc($item['name']) ?></span>
                            <span class="cd-item-qty bidi"><?= esc($item['quantity']) ?></span>
                            <span class="cd-item-price bidi"><?= esc($item['unit_price']) ?></span>
                            <span class="cd-item-total bidi"><?= esc($item['total']) ?></span>
                        </div>
                    <?php endforeach; ?>
                </div>

                <div id="cd-empty" class="cd-empty"<?= count($items) ? ' style="display:none;"' : '' ?>>
                    <i class="ti ti-shopping-cart"></i>
                    <?= esc($labels['empty']) ?>
                </div>
            </div>

            <div class="cd-status">
                <span class="cd-dot"></span>
                <span id="cd-status-text">LIVE</span>
            </div>
        </main>

        <!-- Branding + totals -->
        <aside class="cd-side">
            <div class="cd-brand">
                <?php if (!empty($logo)): ?>
                    <div class="cd-logo"><img src="<?= base_url('uploads/' . esc($logo, 'url')) ?>" alt="<?= esc($company) ?>"></div>
                <?php else: ?>
                    <div class="cd-logo"><img src="<?= base_url('images/baqalin-mark-white.png') ?>" alt="BAQALIN"></div>
                <?php endif; ?>
                <div>
                    <div class="cd-company"><?= esc($company) ?></div>
                    <div class="cd-welcome"><?= esc($labels['welcome']) ?></div>
                </div>
            </div>

            <div>
                <div class="cd-side-title"><?= esc($labels['live_total']) ?></div>
                <div class="cd-totals">
                    <div class="cd-total-row">
                        <span class="cd-total-label"><?= esc($labels['sub_total']) ?></span>
                        <span class="cd-total-value bidi" id="cd-subtotal"><?= esc($subtotal) ?></span>
                    </div>
                    <div class="cd-total-row" id="cd-discount-row"<?= (float) $discount <= 0 ? ' style="display:none;"' : '' ?>>
                        <span class="cd-total-label"><?= esc($labels['discount']) ?></span>
                        <span class="cd-total-value bidi" id="cd-discount"><?= esc($discount) ?></span>
                    </div>
                    <?php foreach ($taxes as $tax): ?>
                        <div class="cd-total-row">
                            <span class="cd-total-label"><?= esc($tax['label']) ?></span>
                            <span class="cd-total-value bidi"><?= esc($tax['amount']) ?></span>
                        </div>
                    <?php endforeach; ?>
                    <div id="cd-taxes"></div>
                    <div class="cd-total-row" id="cd-payments-row"<?= count($payments) ? '' : ' style="display:none;"' ?>>
                        <span class="cd-total-label"><?= esc($labels['amount_paid']) ?></span>
                        <span class="cd-total-value bidi" id="cd-payments-total"><?= esc($payments_total) ?></span>
                    </div>
                </div>
            </div>

            <div id="cd-grand" class="cd-grand">
                <div class="cd-grand-label" id="cd-grand-label"><?= esc($labels['total_due']) ?></div>
                <div class="cd-grand-value" id="cd-grand-value"><?= esc($total) ?></div>
            </div>

            <div class="cd-thanks"><?= esc($labels['thank_you']) ?></div>

            <form method="post" action="<?= site_url('home/setLanguage') ?>" class="pos-lang-switch cd-lang-switch" id="cd_language_form">
                <input type="hidden" name="<?= esc(config('Security')->tokenName) ?>" value="<?= esc(csrf_hash()) ?>">
                <input type="hidden" name="redirect" value="sales/customer_display">
                <button type="submit" name="language_code" value="en" class="pos-lang-btn <?= $language_code === 'en' ? 'active' : '' ?>">EN</button>
                <span class="pos-lang-sep"></span>
                <button type="submit" name="language_code" value="tr" class="pos-lang-btn <?= $language_code === 'tr' ? 'active' : '' ?>">TR</button>
                <span class="pos-lang-sep"></span>
                <button type="submit" name="language_code" value="ar-LB" class="pos-lang-btn <?= str_starts_with($language_code, 'ar') ? 'active' : '' ?>">AR</button>
            </form>
        </aside>
    </div>

    <script src="js/customer-display.js"></script>
</body>

</html>
