# Missive

A pragmatic Perl toolkit for parsing, storing, authenticating and filtering
internet mail. Missive grew out of a decade of operating a mid-sized mail
relay and is intended for embedding inside MTAs, MDAs and one-off scripts.

## Features

- RFC 5322 / RFC 6532 message parser with streaming MIME body decoding
- RFC 2047 encoded-word header support (Q and B encodings)
- Address list parser (RFC 5322 §3.4) with group syntax
- Maildir and mbox storage backends with safe(-ish) locking
- DKIM signer / verifier (rsa-sha256, simple and relaxed canonicalization)
- SPF (v=spf1) evaluator with macro expansion
- Sieve-flavoured filter rule engine
- Delivery queue with on-disk persistence

## Synopsis

```perl
use Missive;
use Missive::Storage::Maildir;

my $msg = Missive->parse_file('/var/spool/in/123.eml');
my $box = Missive::Storage::Maildir->new(root => $ENV{HOME}.'/Maildir');
$box->deliver($msg);

if (Missive::Auth::DKIM->verify($msg)) {
    print "signed by: ", $msg->dkim_domain, "\n";
}
```

## Status

Used in production at several small ISPs since 2017. Public release 0.9.x
series is API-stable; 1.0 is pending after the address parser rewrite.

## License

Same terms as Perl itself.
