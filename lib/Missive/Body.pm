package Missive::Body;

use 5.014;
use strict;
use warnings;

use MIME::Base64 ();

# Transfer-encoding decoders.  decode($encoding, $bytes) returns the
# decoded body.  Unknown encodings are returned verbatim.

sub decode {
    my ($encoding, $bytes) = @_;
    return $bytes unless defined $bytes;
    $encoding = lc($encoding // '');
    return $bytes if $encoding eq '' || $encoding eq '7bit' || $encoding eq '8bit' || $encoding eq 'binary';
    return decode_qp($bytes)     if $encoding eq 'quoted-printable';
    return decode_base64($bytes) if $encoding eq 'base64';
    return $bytes;
}

sub decode_base64 {
    my ($s) = @_;
    return MIME::Base64::decode_base64($s);
}

# Decode a quoted-printable body per RFC 2045 §6.7.
#
# The grammar is:
#   - "=" HEX HEX  -> decoded byte
#   - "=" CRLF     -> soft line break, removed entirely
#   - any other printable -> kept as-is
#
# Soft line breaks may use bare LF in real-world mail; we accept that.
sub decode_qp {
    my ($s) = @_;
    # Soft line breaks first: an "=" at end of line means "no line break here".
    $s =~ s/=\r?\n//g;
    # Hex escapes.
    $s =~ s/=([0-9A-Fa-f]{2})/chr(hex($1))/ge;
    return $s;
}

# Encode 8-bit data as quoted-printable.  Output uses CRLF line endings
# and lines no longer than 76 characters (excluding the trailing CRLF) as
# required by RFC 2045.
sub encode_qp {
    my ($s) = @_;
    my $out = '';
    for my $byte (unpack 'C*', $s) {
        if ($byte == 0x09 || $byte == 0x20 || ($byte >= 0x21 && $byte <= 0x7e && $byte != 0x3d)) {
            $out .= chr($byte);
        } else {
            $out .= sprintf '=%02X', $byte;
        }
    }
    # Wrap at 76 columns with soft line breaks.
    my @lines;
    while (length($out) > 76) {
        my $chunk = substr($out, 0, 75, '');
        push @lines, $chunk . '=';
    }
    push @lines, $out;
    return join("\r\n", @lines);
}

1;
