package Missive::Message;

use 5.014;
use strict;
use warnings;
use Carp ();

# A Missive::Message is a thin wrapper over the parsed RFC 5322 structure.
# Headers are stored as an arrayref of [name, raw_value] pairs to preserve
# both ordering and duplicates.  Header lookups are case-insensitive.

sub new {
    my ($class, %args) = @_;
    my $self = {
        headers => $args{headers} || [],
        body    => defined $args{body} ? $args{body} : '',
        parts   => $args{parts} || [],   # for multipart messages
        epilogue => $args{epilogue},
        preamble => $args{preamble},
    };
    return bless $self, $class;
}

sub headers { $_[0]->{headers} }
sub body    { $_[0]->{body} }
sub parts   { @{ $_[0]->{parts} } }

# Return the first header value with the given name (case-insensitive).
# Returns undef when absent.  Folded headers are returned with folding
# whitespace preserved; call decoded_header() for RFC 2047 decoding.
sub header {
    my ($self, $name) = @_;
    my $want = lc $name;
    for my $h (@{ $self->{headers} }) {
        return $h->[1] if lc($h->[0]) eq $want;
    }
    return undef;
}

# Return all values for the named header, in document order.
sub header_all {
    my ($self, $name) = @_;
    my $want = lc $name;
    return map { $_->[1] } grep { lc($_->[0]) eq $want } @{ $self->{headers} };
}

sub add_header {
    my ($self, $name, $value) = @_;
    push @{ $self->{headers} }, [ $name, $value ];
    return $self;
}

# Replace every existing instance of $name with the single given value.
sub set_header {
    my ($self, $name, $value) = @_;
    my $want = lc $name;
    @{ $self->{headers} } = grep { lc($_->[0]) ne $want } @{ $self->{headers} };
    push @{ $self->{headers} }, [ $name, $value ];
    return $self;
}

sub remove_header {
    my ($self, $name) = @_;
    my $want = lc $name;
    @{ $self->{headers} } = grep { lc($_->[0]) ne $want } @{ $self->{headers} };
    return $self;
}

sub set_body { $_[0]->{body} = $_[1]; $_[0] }

sub content_type {
    my $self = shift;
    my $ct = $self->header('Content-Type') // 'text/plain; charset=us-ascii';
    # primary type/subtype is everything before the first ';'
    my ($type) = split /;/, $ct;
    $type =~ s/^\s+|\s+$//g;
    return lc $type;
}

# Parse Content-Type parameters (charset, boundary, name, ...).  Returns a
# hashref of lowercased parameter names to their unquoted values.
sub content_type_params {
    my $self = shift;
    my $ct = $self->header('Content-Type') // '';
    my %p;
    # strip the type/subtype prefix
    $ct =~ s/^[^;]*;//;
    while ($ct =~ /\s*([A-Za-z0-9\-]+)\s*=\s*("([^"]*)"|([^;\s]+))\s*;?/g) {
        my $name = lc $1;
        my $val  = defined $3 ? $3 : $4;
        $p{$name} = $val;
    }
    return \%p;
}

sub boundary {
    my $self = shift;
    return $self->content_type_params->{boundary};
}

sub charset {
    my $self = shift;
    return $self->content_type_params->{charset} || 'us-ascii';
}

# Render the message back to wire format.  Lines are joined with CRLF as
# required by RFC 5322 §2.1.  Body is emitted verbatim; callers are
# responsible for any required transfer encoding.
sub as_string {
    my $self = shift;
    my $out = '';
    for my $h (@{ $self->{headers} }) {
        $out .= $h->[0] . ': ' . $h->[1] . "\r\n";
    }
    $out .= "\r\n";
    $out .= $self->{body};
    return $out;
}

# Cached DKIM domain (set by Missive::Auth::DKIM->verify when it succeeds).
sub dkim_domain {
    my $self = shift;
    $self->{_dkim_domain} = $_[0] if @_;
    return $self->{_dkim_domain};
}

1;
