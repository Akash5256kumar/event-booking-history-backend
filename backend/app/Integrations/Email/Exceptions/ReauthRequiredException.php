<?php

namespace App\Integrations\Email\Exceptions;

/** The user must reconnect the account (revoked consent, invalid_grant, persistent 401). */
class ReauthRequiredException extends ProviderException {}
