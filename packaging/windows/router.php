<?php

/*
 * Router for PHP's built-in web server (started by BAQALIN.exe):
 *   php -S 127.0.0.1:8085 -t app\public router.php
 *
 * Real files under app\public (CSS, JS, images, fonts) are served directly.
 * Every other request goes to CodeIgniter's front controller.
 */

$docroot = __DIR__ . DIRECTORY_SEPARATOR . 'app' . DIRECTORY_SEPARATOR . 'public';

$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$path = rawurldecode(is_string($path) ? $path : '/');

if ($path !== '/') {
    $file = realpath($docroot . str_replace('/', DIRECTORY_SEPARATOR, $path));

    if ($file !== false
        && str_starts_with($file, $docroot . DIRECTORY_SEPARATOR)
        && is_file($file)) {
        return false; // let the built-in server serve the static file
    }
}

$_SERVER['SCRIPT_NAME']     = '/index.php';
$_SERVER['SCRIPT_FILENAME'] = $docroot . DIRECTORY_SEPARATOR . 'index.php';
chdir($docroot);

require $docroot . DIRECTORY_SEPARATOR . 'index.php';
