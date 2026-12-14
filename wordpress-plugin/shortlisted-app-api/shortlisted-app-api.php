<?php
/**
 * Plugin Name:       ShortListed App API
 * Description:       Backend for the ShortListed mobile app: sign-in, registration, order history, secure pay links and app settings (banners, bag rewards, welcome coupon, COD rules). Products, the bag and checkout use WooCommerce's built-in Store API.
 * Version:           1.0.0
 * Requires at least: 6.2
 * Requires PHP:      7.4
 * Requires Plugins:  woocommerce
 * Text Domain:       sl-app
 */

defined( 'ABSPATH' ) || exit;

/*
 * Some hosts (LiteSpeed/Apache with CGI) drop the Authorization header.
 * The app also sends its credentials in X-SL-Auth; copy them to where
 * WordPress' Application Passwords check looks for them.
 */
if ( empty( $_SERVER['PHP_AUTH_USER'] ) && ! empty( $_SERVER['HTTP_X_SL_AUTH'] ) ) {
	$sl_app_decoded = base64_decode( sanitize_text_field( wp_unslash( $_SERVER['HTTP_X_SL_AUTH'] ) ), true );
	if ( $sl_app_decoded && false !== strpos( $sl_app_decoded, ':' ) ) {
		list( $_SERVER['PHP_AUTH_USER'], $_SERVER['PHP_AUTH_PW'] ) = explode( ':', $sl_app_decoded, 2 );
	}
	unset( $sl_app_decoded );
}

/* ------------------------------------------------------------------ settings */

add_filter(
	'woocommerce_get_settings_general',
	function ( $settings ) {
		$settings[] = array(
			'title' => __( 'Mobile app', 'sl-app' ),
			'type'  => 'title',
			'id'    => 'sl_app_section',
			'desc'  => __( 'Home-screen banners for the ShortListed app. One per line: image URL | title | subtitle | category ID (title, subtitle and category are optional).', 'sl-app' ),
		);
		$settings[] = array(
			'title' => __( 'App banners', 'sl-app' ),
			'id'    => 'sl_app_banners',
			'type'  => 'textarea',
			'css'   => 'min-width:50%;height:120px;',
		);
		$settings[] = array(
			'title' => __( 'Support phone / WhatsApp', 'sl-app' ),
			'id'    => 'sl_app_support_phone',
			'type'  => 'text',
		);
		$settings[] = array( 'type' => 'sectionend', 'id' => 'sl_app_section' );
		return $settings;
	}
);

/* -------------------------------------------------------------------- routes */

add_action(
	'rest_api_init',
	function () {
		$ns = 'sl-app/v1';
		register_rest_route( $ns, '/config', array( 'methods' => 'GET', 'callback' => 'sl_app_config', 'permission_callback' => '__return_true' ) );
		register_rest_route( $ns, '/login', array( 'methods' => 'POST', 'callback' => 'sl_app_login', 'permission_callback' => '__return_true' ) );
		register_rest_route( $ns, '/register', array( 'methods' => 'POST', 'callback' => 'sl_app_register', 'permission_callback' => '__return_true' ) );
		register_rest_route( $ns, '/me', array( 'methods' => 'GET', 'callback' => 'sl_app_me', 'permission_callback' => 'is_user_logged_in' ) );
		register_rest_route( $ns, '/logout', array( 'methods' => 'POST', 'callback' => 'sl_app_logout', 'permission_callback' => 'is_user_logged_in' ) );
		register_rest_route( $ns, '/orders', array( 'methods' => 'GET', 'callback' => 'sl_app_orders', 'permission_callback' => 'is_user_logged_in' ) );
		register_rest_route( $ns, '/pay-link', array( 'methods' => 'POST', 'callback' => 'sl_app_pay_link', 'permission_callback' => 'is_user_logged_in' ) );
	}
);

function sl_app_config() {
	$rewards = array();
	if ( function_exists( 'slrb_settings' ) ) {
		$s = slrb_settings();
		if ( ! empty( $s['enabled'] ) ) {
			if ( ! empty( $s['ship_min'] ) ) {
				$rewards[] = array( 'min' => (float) $s['ship_min'], 'label' => __( 'Free Shipping', 'sl-app' ) );
			}
			if ( ! empty( $s['discount_min'] ) && ! empty( $s['discount_pct'] ) ) {
				$rewards[] = array( 'min' => (float) $s['discount_min'], 'label' => sprintf( '%s%% Off', wc_format_localized_decimal( $s['discount_pct'] ) ) );
			}
			if ( ! empty( $s['gift_min'] ) ) {
				$rewards[] = array( 'min' => (float) $s['gift_min'], 'label' => __( 'Free Gift', 'sl-app' ) );
			}
		}
	}

	$welcome = '';
	$pct     = 10;
	if ( function_exists( 'sl_wo_settings' ) ) {
		$w       = sl_wo_settings();
		$welcome = isset( $w['coupon_code'] ) ? $w['coupon_code'] : '';
		$coupon  = $welcome ? new WC_Coupon( $welcome ) : null;
		if ( $coupon && $coupon->get_id() ) {
			$pct = (int) $coupon->get_amount();
		}
	}

	$banners = array();
	foreach ( preg_split( '/\r\n|\r|\n/', (string) get_option( 'sl_app_banners', '' ) ) as $line ) {
		$parts = array_map( 'trim', explode( '|', $line ) );
		if ( empty( $parts[0] ) || ! wp_http_validate_url( $parts[0] ) ) {
			continue;
		}
		$banners[] = array(
			'image'       => esc_url_raw( $parts[0] ),
			'title'       => isset( $parts[1] ) ? sanitize_text_field( $parts[1] ) : '',
			'subtitle'    => isset( $parts[2] ) ? sanitize_text_field( $parts[2] ) : '',
			'category_id' => isset( $parts[3] ) && '' !== $parts[3] ? absint( $parts[3] ) : null,
		);
	}

	$titles = array();
	foreach ( WC()->payment_gateways()->payment_gateways() as $id => $gw ) {
		if ( 'yes' === $gw->enabled ) {
			$titles[ $id ] = wp_strip_all_tags( $gw->get_title() );
		}
	}

	$data = array(
		'rewards'            => $rewards,
		'welcome_coupon'     => $welcome,
		'welcome_pct'        => $pct,
		'cod_blocked_states' => function_exists( 'slle_cod_blocked_states' ) ? slle_cod_blocked_states() : new stdClass(),
		'banners'            => $banners,
		'payment_titles'     => $titles,
		'support_phone'      => (string) get_option( 'sl_app_support_phone', '' ),
	);
	if ( ! function_exists( 'slrb_settings' ) ) {
		unset( $data['rewards'] ); // App falls back to its built-in tiers.
	}
	return rest_ensure_response( $data );
}

/** Creates an Application Password for the app and returns the Basic token. */
function sl_app_issue_token( WP_User $user ) {
	if ( ! wp_is_application_passwords_available_for_user( $user ) ) {
		return new WP_Error( 'sl_app_no_app_passwords', __( 'App sign-in is not available on this store (Application Passwords are turned off or the site is not on HTTPS).', 'sl-app' ), array( 'status' => 500 ) );
	}
	$created = WP_Application_Passwords::create_new_application_password(
		$user->ID,
		array( 'name' => sprintf( 'ShortListed app %s', wp_date( 'Y-m-d H:i' ) ) )
	);
	if ( is_wp_error( $created ) ) {
		return $created;
	}
	return base64_encode( $user->user_login . ':' . $created[0] );
}

function sl_app_user_data( WP_User $user ) {
	$c = new WC_Customer( $user->ID );
	return array(
		'id'         => $user->ID,
		'email'      => $user->user_email,
		'first_name' => $c->get_first_name() ? $c->get_first_name() : $c->get_billing_first_name(),
		'last_name'  => $c->get_last_name(),
		'billing'    => $c->get_billing(),
		'shipping'   => $c->get_shipping(),
	);
}

function sl_app_rate_limited( $key ) {
	$k     = 'sl_app_rl_' . md5( $key );
	$tries = (int) get_transient( $k );
	if ( $tries >= 8 ) {
		return true;
	}
	set_transient( $k, $tries + 1, 15 * MINUTE_IN_SECONDS );
	return false;
}

function sl_app_client_ip() {
	return isset( $_SERVER['REMOTE_ADDR'] ) ? sanitize_text_field( wp_unslash( $_SERVER['REMOTE_ADDR'] ) ) : '';
}

function sl_app_login( WP_REST_Request $req ) {
	$login    = trim( (string) $req->get_param( 'username' ) );
	$password = (string) $req->get_param( 'password' );
	if ( '' === $login || '' === $password ) {
		return new WP_Error( 'sl_app_missing', __( 'Enter your email and password.', 'sl-app' ), array( 'status' => 400 ) );
	}
	if ( sl_app_rate_limited( 'login|' . sl_app_client_ip() ) ) {
		return new WP_Error( 'sl_app_slow_down', __( 'Too many attempts. Please try again in 15 minutes.', 'sl-app' ), array( 'status' => 429 ) );
	}
	$user = wp_authenticate( $login, $password );
	if ( is_wp_error( $user ) ) {
		return new WP_Error( 'sl_app_bad_login', __( 'Incorrect email or password.', 'sl-app' ), array( 'status' => 401 ) );
	}
	$token = sl_app_issue_token( $user );
	if ( is_wp_error( $token ) ) {
		return $token;
	}
	return rest_ensure_response( array( 'token' => $token, 'user' => sl_app_user_data( $user ) ) );
}

function sl_app_register( WP_REST_Request $req ) {
	if ( 'yes' !== get_option( 'woocommerce_enable_myaccount_registration', 'no' ) && 'yes' !== get_option( 'woocommerce_enable_signup_and_login_from_checkout', 'no' ) ) {
		return new WP_Error( 'sl_app_closed', __( 'New accounts are not open on this store.', 'sl-app' ), array( 'status' => 403 ) );
	}
	if ( sl_app_rate_limited( 'register|' . sl_app_client_ip() ) ) {
		return new WP_Error( 'sl_app_slow_down', __( 'Too many attempts. Please try again later.', 'sl-app' ), array( 'status' => 429 ) );
	}
	$email    = sanitize_email( (string) $req->get_param( 'email' ) );
	$password = (string) $req->get_param( 'password' );
	$first    = sanitize_text_field( (string) $req->get_param( 'first_name' ) );
	$phone    = preg_replace( '/\D/', '', (string) $req->get_param( 'phone' ) );
	if ( ! is_email( $email ) ) {
		return new WP_Error( 'sl_app_email', __( 'Enter a valid email address.', 'sl-app' ), array( 'status' => 400 ) );
	}
	if ( strlen( $password ) < 8 ) {
		return new WP_Error( 'sl_app_password', __( 'Password must be at least 8 characters.', 'sl-app' ), array( 'status' => 400 ) );
	}
	$id = wc_create_new_customer( $email, '', $password, array( 'first_name' => $first ) );
	if ( is_wp_error( $id ) ) {
		return new WP_Error( $id->get_error_code(), wp_strip_all_tags( $id->get_error_message() ), array( 'status' => 400 ) );
	}
	$c = new WC_Customer( $id );
	$c->set_billing_first_name( $first );
	$c->set_billing_email( $email );
	if ( $phone ) {
		$c->set_billing_phone( $phone );
	}
	$c->save();
	$user  = get_user_by( 'id', $id );
	$token = sl_app_issue_token( $user );
	if ( is_wp_error( $token ) ) {
		return $token;
	}
	return rest_ensure_response( array( 'token' => $token, 'user' => sl_app_user_data( $user ) ) );
}

function sl_app_me() {
	return rest_ensure_response( sl_app_user_data( wp_get_current_user() ) );
}

/** Revokes the Application Password this request was signed with. */
function sl_app_logout() {
	$uuid = rest_get_authenticated_app_password();
	if ( $uuid ) {
		WP_Application_Passwords::delete_application_password( get_current_user_id(), $uuid );
	}
	return rest_ensure_response( array( 'ok' => true ) );
}

function sl_app_orders() {
	$orders = wc_get_orders(
		array(
			'customer_id' => get_current_user_id(),
			'limit'       => 50,
			'orderby'     => 'date',
			'order'       => 'DESC',
		)
	);
	$out = array();
	foreach ( $orders as $o ) {
		$items = array();
		foreach ( $o->get_items() as $item ) {
			$items[] = sprintf( '%s × %d', $item->get_name(), $item->get_quantity() );
		}
		$out[] = array(
			'id'      => $o->get_id(),
			'number'  => $o->get_order_number(),
			'status'  => $o->get_status(),
			'date'    => $o->get_date_created() ? wc_format_datetime( $o->get_date_created() ) : '',
			'total'   => (float) $o->get_total(),
			'items'   => $items,
			'pay_url' => $o->needs_payment() ? $o->get_checkout_payment_url() : null,
		);
	}
	return rest_ensure_response( $out );
}

/*
 * The app shows the store's payment page in a web view, where the customer
 * is not signed in, and WooCommerce only lets the order's own customer pay
 * for it. This returns a one-time link (valid 5 minutes) that signs the
 * customer in on the web view and then opens the payment page.
 */
function sl_app_pay_link( WP_REST_Request $req ) {
	$order = wc_get_order( absint( $req->get_param( 'order_id' ) ) );
	if ( ! $order || (int) $order->get_customer_id() !== get_current_user_id() ) {
		return new WP_Error( 'sl_app_order', __( 'Order not found.', 'sl-app' ), array( 'status' => 404 ) );
	}
	$target = (string) $req->get_param( 'redirect' );
	$target = $target ? wp_validate_redirect( $target, '' ) : '';
	if ( ! $target ) {
		$target = $order->get_checkout_payment_url();
	}
	$code = wp_generate_password( 40, false );
	set_transient(
		'sl_app_pay_' . hash( 'sha256', $code ),
		array( 'user' => get_current_user_id(), 'url' => $target ),
		5 * MINUTE_IN_SECONDS
	);
	return rest_ensure_response( array( 'url' => add_query_arg( 'sl_app_pay', $code, home_url( '/' ) ) ) );
}

add_action(
	'init',
	function () {
		if ( empty( $_GET['sl_app_pay'] ) ) { // phpcs:ignore WordPress.Security.NonceVerification
			return;
		}
		$code = sanitize_text_field( wp_unslash( $_GET['sl_app_pay'] ) ); // phpcs:ignore WordPress.Security.NonceVerification
		$key  = 'sl_app_pay_' . hash( 'sha256', $code );
		$data = get_transient( $key );
		delete_transient( $key );
		if ( ! is_array( $data ) || empty( $data['user'] ) ) {
			wp_safe_redirect( wc_get_page_permalink( 'myaccount' ) );
			exit;
		}
		wp_set_current_user( (int) $data['user'] );
		wp_set_auth_cookie( (int) $data['user'], false, is_ssl() );
		wp_safe_redirect( $data['url'] );
		exit;
	},
	1
);
