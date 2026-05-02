package Missive;

use 5.014;
use strict;
use warnings;
use Carp ();

use Missive::Message;
use Missive::Parser;
use Missive::Address;

our $VERSION = '0.9.4';

# Default size limit for slurped messages.  Larger messages must use the
# streaming parser interface (Missive::Parser->new->feed(...)).  The limit
# is 64 MiB which comfortably covers any RFC-conformant mail.
our $MAX_MESSAGE_BYTES = 64 * 1024 * 1024;

sub parse {
    my ($class, $data) = @_;
    Carp::croak("parse() requires a scalar of message bytes")
        unless defined $data && !ref $data;

    if (length($data) > $MAX_MESSAGE_BYTES) {
        Carp::croak("message exceeds MAX_MESSAGE_BYTES");
    }

    return Missive::Parser->new->parse_string($data);
}

sub parse_file {
    my ($class, $path) = @_;
    Carp::croak("parse_file() requires a path") unless defined $path;

    open(my $fh, "<$path") or Carp::croak("open $path: $!");
    binmode $fh;
    local $/;
    my $data = <$fh>;
    close $fh;

    return $class->parse($data);
}

# Convenience: build an outgoing message.  Headers are an arrayref of
# [Name => Value] pairs so callers can preserve ordering and emit duplicate
# headers (e.g. Received).  Body is treated as 8-bit; callers wanting
# transfer-encoding should pre-encode and set the appropriate header.
sub build {
    my ($class, %args) = @_;
    my $headers = $args{headers} || [];
    my $body    = defined $args{body} ? $args{body} : '';

    my $msg = Missive::Message->new;
    for (my $i = 0; $i < @$headers; $i += 2) {
        $msg->add_header($headers->[$i], $headers->[$i+1]);
    }
    $msg->set_body($body);
    return $msg;
}

1;

__END__

=head1 NAME

Missive - mail parsing, storage, authentication and filtering

=head1 SEE ALSO

L<Missive::Parser>, L<Missive::Message>, L<Missive::Address>,
L<Missive::Storage::Maildir>, L<Missive::Storage::Mbox>,
L<Missive::Auth::DKIM>, L<Missive::Auth::SPF>, L<Missive::Filter>.

=cut
