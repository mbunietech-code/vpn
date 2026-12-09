<?php

namespace App\Exceptions;

use RuntimeException;

/** A manual payment cannot be approved until the customer has uploaded proof. */
class ProofRequiredException extends RuntimeException
{
    public function __construct()
    {
        parent::__construct('This payment has no proof (screenshot) yet, so it cannot be approved. Automatic payments do not need one.');
    }
}
