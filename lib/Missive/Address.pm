package Missive::Address;

use 5.014;
use strict;
use warnings;

# RFC 5322 §3.4 address parser.
#
# Supports mailbox, mailbox-list, address, address-list and group syntax.
# This is intentionally permissive -- in real-world mail you encounter
# every imaginable malformed input.  We aim to extract a useful display
# name and addr-spec wherever possible, falling back to a "raw" record.

sub new {
    my ($class, %args) = @_;
    return bless {
        name    => $args{name},
        address => $args{address},
        comment => $args{comment},
        group   => $args{group},
    }, $class;
}

sub name    { $_[0]->{name} }
sub address { $_[0]->{address} }
sub comment { $_[0]->{comment} }
sub group   { $_[0]->{group} }

sub local_part {
    my $self = shift;
    return undef unless defined $self->{address};
    my ($lp) = split /\@/, $self->{address}, 2;
    return $lp;
}

sub domain {
    my $self = shift;
    return undef unless defined $self->{address};
    my (undef, $d) = split /\@/, $self->{address}, 2;
    return $d;
}

# Parse an address-list (commas separate addresses) into a list of
# Missive::Address objects.  Group syntax is flattened: members of a group
# inherit the group display name.
sub parse_list {
    my ($class, $s) = @_;
    return () unless defined $s && length $s;

    my @out;
    my @tokens = _split_top_level($s, qr/,/);
    for my $tok (@tokens) {
        $tok =~ s/^\s+|\s+$//g;
        next if $tok eq '';

        # Group: "DisplayName: addr1, addr2, ...;"
        if ($tok =~ /^([^:<]*?):(.*);\s*$/) {
            my ($gname, $members) = ($1, $2);
            $gname =~ s/^\s+|\s+$//g;
            for my $m (_split_top_level($members, qr/,/)) {
                my $a = _parse_one($m);
                next unless $a;
                $a->{group} = $gname;
                push @out, $a;
            }
            next;
        }

        my $a = _parse_one($tok);
        push @out, $a if $a;
    }
    return @out;
}

# Parse a single mailbox: either "addr-spec" or "Display Name <addr-spec>".
sub _parse_one {
    my ($tok) = @_;
    $tok =~ s/^\s+|\s+$//g;
    return undef if $tok eq '';

    my ($comment, $rest) = ('', $tok);
    # Pull out a trailing parenthesised comment, if any.
    if ($rest =~ s/\(([^)]*)\)\s*$//) {
        $comment = $1;
    }

    if ($rest =~ /^(.*?)<\s*([^>]+)\s*>\s*$/) {
        my ($name, $addr) = ($1, $2);
        $name =~ s/^\s+|\s+$//g;
        # Strip surrounding quotes from the display name if present.
        if ($name =~ /^"(.*)"$/) {
            $name = $1;
            $name =~ s/\\(.)/$1/g;
        }
        return __PACKAGE__->new(
            name    => $name eq '' ? undef : $name,
            address => $addr,
            comment => $comment eq '' ? undef : $comment,
        );
    }

    # Bare addr-spec.
    return __PACKAGE__->new(
        address => $rest,
        comment => $comment eq '' ? undef : $comment,
    );
}

# Split $s on $sep at the top level only, respecting double-quoted strings,
# parentheses (RFC 5322 comments) and angle brackets.  Backslash escapes
# inside quoted strings are honoured.
sub _split_top_level {
    my ($s, $sep) = @_;
    my @out;
    my $buf = '';
    my $depth_paren = 0;
    my $depth_angle = 0;
    my $in_quote    = 0;
    my $i = 0;
    my $len = length $s;
    while ($i < $len) {
        my $c = substr($s, $i, 1);
        if ($in_quote) {
            if ($c eq '\\' && $i + 1 < $len) {
                $buf .= $c . substr($s, $i + 1, 1);
                $i += 2;
                next;
            }
            $in_quote = 0 if $c eq '"';
            $buf .= $c;
        }
        elsif ($c eq '"') {
            $in_quote = 1;
            $buf .= $c;
        }
        elsif ($c eq '(') {
            $depth_paren++;
            $buf .= $c;
        }
        elsif ($c eq ')') {
            $depth_paren-- if $depth_paren > 0;
            $buf .= $c;
        }
        elsif ($c eq '<') {
            $depth_angle++;
            $buf .= $c;
        }
        elsif ($c eq '>') {
            $depth_angle-- if $depth_angle > 0;
            $buf .= $c;
        }
        elsif ($depth_paren == 0 && $depth_angle == 0 && $c =~ $sep) {
            push @out, $buf;
            $buf = '';
        }
        else {
            $buf .= $c;
        }
        $i++;
    }
    push @out, $buf if length $buf;
    return @out;
}

# Format an address back to RFC 5322 syntax.  Display names containing
# special characters are quoted; bytes outside ASCII are RFC 2047 encoded
# via Missive::Header.
sub format {
    my $self = shift;
    require Missive::Header;
    my $name = $self->{name};
    my $addr = $self->{address} // '';
    return $addr unless defined $name && length $name;

    # Encode non-ASCII display names.
    if ($name =~ /[^\x20-\x7e]/) {
        $name = Missive::Header::encode_word($name);
    }
    elsif ($name =~ /[",;<>@\\.]/) {
        # Quote and backslash-escape internal quotes and backslashes.
        $name =~ s/(["\\])/\\$1/g;
        $name = qq{"$name"};
    }
    return "$name <$addr>";
}

1;
