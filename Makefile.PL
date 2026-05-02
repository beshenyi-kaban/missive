use 5.014;
use strict;
use warnings;
use ExtUtils::MakeMaker;

WriteMakefile(
    NAME             => 'Missive',
    VERSION_FROM     => 'lib/Missive.pm',
    ABSTRACT         => 'Mail parsing, storage, authentication and filtering',
    AUTHOR           => 'Missive Contributors',
    LICENSE          => 'perl_5',
    MIN_PERL_VERSION => '5.014',
    PREREQ_PM        => {
        'MIME::Base64'   => 0,
        'Digest::SHA'    => 0,
        'Digest::MD5'    => 0,
        'Crypt::OpenSSL::RSA' => 0,
        'Net::DNS'       => 0,
        'Storable'       => 0,
        'Encode'         => 0,
        'Time::HiRes'    => 0,
        'Sys::Hostname'  => 0,
        'Fcntl'          => 0,
    },
    TEST_REQUIRES => {
        'Test::More' => '0.98',
    },
    META_MERGE => {
        'meta-spec' => { version => 2 },
        resources => {
            repository => {
                type => 'git',
                url  => 'https://example.invalid/missive.git',
                web  => 'https://example.invalid/missive',
            },
        },
    },
    dist  => { COMPRESS => 'gzip -9f', SUFFIX => 'gz' },
    clean => { FILES => 'Missive-*' },
);
