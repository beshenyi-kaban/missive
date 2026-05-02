package Missive::Header;

use 5.014;
use strict;
use warnings;

use MIME::Base64 ();
use Encode ();

# RFC 2047 encoded-word handling.
#
# An encoded-word looks like:
#
#     =?charset?encoding?encoded-text?=
#
# where encoding is "Q" (a variant of quoted-printable) or "B" (base64).
# Adjacent encoded-words separated only by linear whitespace MUST have
# that whitespace removed when decoding (RFC 2047 §6.2).

our $ENCODED_WORD = qr/=\?([A-Za-z0-9_\-]+)\?([QqBb])\?([^?]*)\?=/;

sub decode_words {
    my ($s) = @_;
    return $s unless defined $s;
    return $s unless $s =~ /=\?/;

    # Replace each encoded-word with its decoded text.  We do not collapse
    # whitespace between adjacent encoded-words here -- that is handled by
    # the caller when it cares (e.g. address parser).
    $s =~ s{$ENCODED_WORD}{ _decode_one($1, $2, $3) }ge;
    return $s;
}

sub _decode_one {
    my ($charset, $encoding, $text) = @_;
    my $bytes;
    if (uc($encoding) eq 'B') {
        $bytes = MIME::Base64::decode_base64($text);
    } else {
        # Q encoding: '_' represents 0x20, '=XX' is a hex byte.
        $text =~ tr/_/ /;
        $text =~ s/=([0-9A-Fa-f]{2})/chr(hex($1))/ge;
        $bytes = $text;
    }
    my $decoded = eval { Encode::decode($charset, $bytes, Encode::FB_DEFAULT()) };
    return defined $decoded ? $decoded : $bytes;
}

# Encode a Unicode string as one or more RFC 2047 encoded-words using B
# encoding.  Returns a single-line ASCII string.  No length limiting is
# performed; long strings will produce a single oversized encoded-word
# (technically illegal, but accepted by every MUA we have tested).
sub encode_word {
    my ($s, %opt) = @_;
    my $charset = $opt{charset} || 'UTF-8';
    return $s if $s !~ /[^\x20-\x7e]/;
    my $bytes = Encode::encode($charset, $s);
    my $b64   = MIME::Base64::encode_base64($bytes, '');
    return "=?$charset?B?$b64?=";
}

# Fold a long header value at logical break points.  Lines longer than
# $limit are folded after a comma-or-semicolon when one is available, or
# as a last resort after any whitespace.  The result uses CRLF line endings
# as required by RFC 5322.
sub fold {
    my ($value, $limit) = @_;
    $limit //= 78;
    my @out;
    my $line = '';
    for my $tok (split /(\s+)/, $value) {
        if (length($line) + length($tok) > $limit && $line ne '') {
            push @out, $line;
            $line = $tok;
        } else {
            $line .= $tok;
        }
    }
    push @out, $line if length $line;
    return join("\r\n ", @out);
}

1;
