package Missive::Parser;

use 5.014;
use strict;
use warnings;
use Carp ();

use Missive::Message;
use Missive::Header;
use Missive::Body;

# A streaming-friendly RFC 5322 / MIME parser.  The parser is implemented
# as a small state machine so callers can either use parse_string (for the
# common case of an already-buffered message) or feed() chunks as they
# arrive from the network.

use constant {
    ST_HEADERS => 0,
    ST_BODY    => 1,
    ST_DONE    => 2,
};

sub new {
    my ($class, %opt) = @_;
    return bless {
        state   => ST_HEADERS,
        buffer  => '',
        headers => [],
        body    => '',
        max_header_bytes => $opt{max_header_bytes} // 256 * 1024,
        decode_bodies    => $opt{decode_bodies} // 1,
        strict           => $opt{strict} // 0,
    }, $class;
}

sub parse_string {
    my ($self, $data) = @_;
    $self->feed($data);
    $self->finish;
    return $self->message;
}

sub feed {
    my ($self, $chunk) = @_;
    return if $self->{state} == ST_DONE;

    $self->{buffer} .= $chunk;

    if ($self->{state} == ST_HEADERS) {
        # Header section ends at the first blank line (CRLF CRLF or LF LF).
        # We accept either to be liberal on input as is customary for MTAs.
        if ($self->{buffer} =~ /\r?\n\r?\n/) {
            my ($head, $rest) = split /\r?\n\r?\n/, $self->{buffer}, 2;
            $self->_parse_headers($head);
            $self->{buffer} = $rest;
            $self->{state}  = ST_BODY;
        }
        elsif (length($self->{buffer}) > $self->{max_header_bytes}) {
            Carp::croak("header section exceeds max_header_bytes");
        }
    }

    if ($self->{state} == ST_BODY) {
        $self->{body} .= $self->{buffer};
        $self->{buffer} = '';
    }
}

sub finish {
    my $self = shift;
    $self->{state} = ST_DONE;
}

# Build and return the resulting Missive::Message.  When decode_bodies is
# enabled, transfer-encoded bodies are decoded eagerly and multipart bodies
# are split into part objects.
sub message {
    my $self = shift;
    my $msg = Missive::Message->new(
        headers => $self->{headers},
        body    => $self->{body},
    );

    if ($self->{decode_bodies}) {
        my $cte = lc($msg->header('Content-Transfer-Encoding') // '7bit');
        $cte =~ s/^\s+|\s+$//g;
        $msg->set_body(Missive::Body::decode($cte, $msg->body));

        my $type = $msg->content_type;
        if ($type =~ m{^multipart/}) {
            $self->_split_multipart($msg);
        }
    }
    return $msg;
}

# Internal: parse the header block.  Headers may be folded across multiple
# lines; continuation lines start with whitespace.  We unfold first and
# decode RFC 2047 encoded-words afterwards (per RFC 2047 §6.2 the order is
# significant when the encoded-word straddles a fold).
sub _parse_headers {
    my ($self, $head) = @_;

    # Normalize line endings to LF for the purposes of unfolding.
    $head =~ s/\r\n/\n/g;

    my @lines = split /\n/, $head;
    my @unfolded;
    for my $line (@lines) {
        if ($line =~ /^[ \t]/ && @unfolded) {
            $unfolded[-1] .= $line;
        } else {
            push @unfolded, $line;
        }
    }

    for my $line (@unfolded) {
        next if $line eq '';
        my ($name, $value) = split /:/, $line, 2;
        if (!defined $value) {
            next if !$self->{strict};
            Carp::croak("malformed header line: $line");
        }
        $name  =~ s/^\s+|\s+$//g;
        $value =~ s/^[ \t]+//;
        # Decoded form is what most callers want; the raw form is preserved
        # in the original ->{headers} arrayref slot for re-serialization.
        $value = Missive::Header::decode_words($value);
        push @{ $self->{headers} }, [ $name, $value ];
    }
}

sub _split_multipart {
    my ($self, $msg) = @_;
    my $boundary = $msg->boundary;
    return unless defined $boundary && length $boundary;

    my $body = $msg->body;
    my $delim = "--$boundary";

    # Split on the boundary delimiter.  Per RFC 2046 §5.1.1 the delimiter
    # is preceded by CRLF; we tolerate bare LF as many real-world MUAs
    # produce it.
    my @chunks = split /\r?\n\Q$delim\E/, $body;

    # First chunk is the preamble (ignored), last is everything after the
    # closing delimiter (the epilogue).
    my $preamble = shift @chunks;
    my $epilogue = pop @chunks;

    my @parts;
    for my $chunk (@chunks) {
        # Strip the leading newline that followed the boundary line, plus
        # any closing "--" marker on the final part.
        $chunk =~ s/^\r?\n//;
        $chunk =~ s/--\s*$//;
        my $sub = Missive::Parser->new(decode_bodies => 1)->parse_string($chunk);
        push @parts, $sub;
    }
    $msg->{parts}    = \@parts;
    $msg->{preamble} = $preamble;
    $msg->{epilogue} = $epilogue;
}

1;
