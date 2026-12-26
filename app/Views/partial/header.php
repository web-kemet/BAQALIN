<?php
/**
 * @var object $user_info
 * @var array $allowed_modules
 * @var CodeIgniter\HTTP\IncomingRequest $request
 * @var array $config
 */

use Config\Services;

$request = Services::request();

// Active language drives both the HTML direction and the stylesheet variant.
$pos_language_code = current_language_code();
$pos_is_rtl = is_rtl_language($pos_language_code);
$pos_dir = $pos_is_rtl ? 'rtl' : 'ltr';

// Where to return after a language switch (path only, no host).
$pos_redirect = trim((string) $request->getUri()->getPath(), '/');

// Quick-switch targets: English, Turkish, Arabic (Lebanon).
$pos_language_options = [
    'en'    => 'EN',
    'tr'    => 'TR',
    'ar-LB' => 'AR',
];
?>

<!doctype html>
<html lang="<?= esc($pos_language_code) ?>" dir="<?= esc($pos_dir) ?>">

<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <base href="<?= base_url() ?>">
    <title><?= esc($config['company']) . ' | ' . lang('Common.powered_by', ['app' => 'BAQALIN', 'version' => esc(config('App')->application_version)]) ?></title>
    <meta name="robots" content="noindex, nofollow">
    <link rel="shortcut icon" type="image/x-icon" href="images/favicon.ico">
    <?php $theme = (empty($config['theme']) ? 'flatly' : esc($config['theme'])); ?>
    <link rel="stylesheet" href="resources/bootswatch/<?= "$theme" ?>/bootstrap.min.css">

    <?php if (ENVIRONMENT == 'development' || get_cookie('debug') == 'true' || $request->getGet('debug') == 'true') : ?>
        <!-- inject:debug:css -->
        <!-- endinject -->
        <!-- inject:debug:js -->
        <!-- endinject -->
        <!-- inject:debug:deferred:js -->
        <!-- endinject -->
    <?php else : ?>
        <!-- inject:prod:css -->
        <!-- endinject -->
        <!-- inject:prod:js -->
        <!-- endinject -->
        <!-- inject:prod:deferred:js -->
        <!-- endinject -->
    <?php endif; ?>

    <!-- Locally vendored UI stack (100% offline, no CDN) -->
    <link rel="stylesheet" href="assets/vendor/tabler-icons/tabler-icons.css">
    <link rel="stylesheet" href="assets/vendor/fonts/inter/inter.css">
    <link rel="stylesheet" href="assets/vendor/fonts/cairo/cairo.css">
    <link rel="stylesheet" href="assets/vendor/sweetalert2/sweetalert2.min.css">
    <link rel="stylesheet" href="assets/vendor/notyf/notyf.min.css">
    <?php if ($pos_is_rtl) : ?>
        <link rel="stylesheet" href="css/custom-pos-rtl.css">
    <?php else : ?>
        <link rel="stylesheet" href="css/custom-pos.css">
    <?php endif; ?>

    <script src="assets/vendor/sweetalert2/sweetalert2.min.js"></script>
    <script src="assets/vendor/notyf/notyf.min.js"></script>
    <script src="js/pos-ui.js"></script>

    <?= view('partial/header_js') ?>
    <?= view('partial/lang_lines') ?>

    <?php if (session()->getFlashdata('pos_language_switched')) : ?>
        <script>window.POS_LANGUAGE_SWITCHED = <?= json_encode(lang('Common.language_switched'), JSON_UNESCAPED_UNICODE) ?>;</script>
    <?php endif; ?>

    <style>
        html {
            overflow: auto;
        }
    </style>
</head>

<body>
    <div class="wrapper">
        <div class="topbar">
            <div class="container">
                <div class="navbar-left">
                    <div id="liveclock"><?= date($config['dateformat'] . ' ' . $config['timeformat']) ?></div>
                </div>

                <div class="navbar-right" style="margin: 0; display: flex; align-items: center; gap: 10px;">
                    <!-- Quick language switcher: session-scoped, keeps the register cart -->
                    <form method="post" action="<?= site_url('home/setLanguage') ?>" class="pos-lang-switch" id="pos_language_form" title="<?= lang('Common.language_switched') ?>">
                        <input type="hidden" name="<?= esc(config('Security')->tokenName) ?>" value="<?= esc(csrf_hash()) ?>">
                        <input type="hidden" name="redirect" value="<?= esc($pos_redirect) ?>">
                        <button type="submit" name="language_code" value="en" class="pos-lang-btn <?= $pos_language_code === 'en' ? 'active' : '' ?>">EN</button>
                        <span class="pos-lang-sep"></span>
                        <button type="submit" name="language_code" value="tr" class="pos-lang-btn <?= $pos_language_code === 'tr' ? 'active' : '' ?>">TR</button>
                        <span class="pos-lang-sep"></span>
                        <button type="submit" name="language_code" value="ar-LB" class="pos-lang-btn <?= str_starts_with($pos_language_code, 'ar') ? 'active' : '' ?>">AR</button>
                    </form>

                    <a href="<?= site_url('sales/customer_display') ?>" target="_blank" rel="noopener" class="pos-cd-link" title="<?= lang('Sales.customer_display') ?>" aria-label="<?= lang('Sales.customer_display') ?>">
                        <i class="ti ti-device-desktop"></i>
                    </a>

                    <?= anchor("home/changePassword/{$user_info->person_id}", esc(html_entity_decode("{$user_info->first_name} {$user_info->last_name}", ENT_QUOTES | ENT_HTML5, 'UTF-8')), ['class' => 'modal-dlg', 'data-btn-submit' => lang('Common.submit'), 'title' => lang('Employees.change_password')]) ?>
                    <span>&nbsp;|&nbsp;</span>
                    <?= form_open('home/logout', ['id' => 'logout_form', 'style' => 'display: inline;']) ?>
                        <button type="submit" id="logout_button" class="btn-link" style="padding: 0; border: none; background: none; color: inherit;"><?= lang('Login.logout') ?></button>
                    <?= form_close() ?>
                </div>

                <div class="navbar-center" style="text-align: center;">
                    <strong><?= esc($config['company']) ?></strong>
                </div>
            </div>
        </div>

        <div class="navbar navbar-default" role="navigation">
            <div class="container">
                <div class="navbar-header">
                    <button type="button" class="navbar-toggle collapsed" data-toggle="collapse" data-target=".navbar-collapse">
                        <span class="sr-only">Toggle navigation</span>
                        <span class="icon-bar"></span>
                        <span class="icon-bar"></span>
                        <span class="icon-bar"></span>
                    </button>

                    <a class="navbar-brand hidden-sm d-inline-flex align-items-center gap-2" href="<?= site_url() ?>"><img src="<?= base_url('images/logo.png') ?>" alt="" height="28" style="height:28px;width:auto;">BAQALIN</a>
                </div>

                <div class="navbar-collapse collapse">
                    <ul class="nav navbar-nav navbar-right">
                        <?php foreach ($allowed_modules as $module): ?>
                            <li class="<?= $module->module_id == $request->getUri()->getSegment(1) ? 'active' : '' ?>">
                                <a href="<?= base_url($module->module_id) ?>" title="<?= lang("Module.$module->module_id") ?>" class="menu-icon">
                                    <img src="<?= base_url("images/menubar/$module->module_id.svg") ?>" style="border: none;" alt="Module Icon"><br>
                                    <?= lang('Module.' . $module->module_id) ?>
                                </a>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                </div>
            </div>
        </div>

        <div class="container">
            <div class="row">
