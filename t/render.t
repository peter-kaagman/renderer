use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);

my $app = do './app.psgi' or die $@ || $!;

sub request {
    my ($text, %env) = @_;

    open my $fh, '<', \$text or die $!;

    return $app->({
        PATH_INFO      => '/render/mermaid',
        REQUEST_METHOD => 'POST',
        CONTENT_TYPE   => 'text/plain',
        CONTENT_LENGTH => length($text),
        'psgi.input'   => $fh,
        %env,
    });
}

# HTTP validation

is request('', PATH_INFO => '/')->[0],
    404, 'Unknown endpoint';

is request('', REQUEST_METHOD => 'GET')->[0],
    405, 'Unsupported HTTP method';

is request('', CONTENT_TYPE => 'text/html')->[0],
    415, 'Unsupported content type';

is request('', CONTENT_LENGTH => undef)->[0],
    411, 'Missing content length';

is request('', CONTENT_LENGTH => 70000)->[0],
    413, 'Diagram too large';

is request('', CONTENT_LENGTH => 1)->[0],
    400, 'Incomplete request';

is request('  ')->[0],
    400, 'Empty diagram';

# Renderer error handling

{
    no warnings 'redefine';

    local *Renderer::Mermaid::render = sub {
        return {
            success => 0,
            error   => 'timeout',
            message => 'Rendering timed out',
        };
    };

    is request('x')->[0], 504, 'Render timeout';

    local *Renderer::Mermaid::render = sub {
        return {
            success => 0,
            error   => 'renderer',
            message => 'Rendering failed',
        };
    };

    is request('x')->[0], 502, 'Renderer failure';

    local *Renderer::Mermaid::render = sub {
        return {
            success => 0,
            error   => 'syntax',
            message => 'Parse error on line 3',
        };
    };

    is request('x')->[0], 422, 'Invalid Mermaid syntax';

    local *Renderer::Mermaid::render = sub {
        die "Unexpected internal failure\n";
    };

    my $warning = '';
    local $SIG{__WARN__} = sub { $warning .= shift };

    is request('x')->[0], 500, 'Unexpected exception';
    like $warning, qr/Unexpected internal failure/,
        'Internal exception logged';
}

# Regression test: ANSI colours and stacktrace filtering

{
    my $dir = tempdir(CLEANUP => 1);
    my $mock = "$dir/mmdc";

    open my $fh, '>', $mock or die $!;

    print {$fh} <<'MOCK';
#!/usr/bin/env perl
use strict;
use warnings;

print STDERR "\x1b[31mError: Parse error on line 3:\x1b[39m\n";
print STDERR "\x1b[31mA --> B[Broken\x1b[39m\n";
print STDERR "\x1b[31m--------------^\x1b[39m\n";
print STDERR "\x1b[31mExpecting closing bracket\x1b[39m\n";
print STDERR "\x1b[31mParser.parseError (/home/test/mermaid.js:123:4)\x1b[39m\n";
print STDERR "\x1b[31m    at async renderMermaid (/home/test/index.js:12:3)\x1b[39m\n";

exit 1;
MOCK

    close $fh or die $!;
    chmod 0755, $mock or die $!;

    local $ENV{MMDC} = $mock;

    my $r = request('Invalid diagram');
    my $body = $r->[2][0];

    is $r->[0], 422, 'Parser error returns 422';

    like $body, qr/Parse error on line 3/,
        'Parser message preserved';

    like $body, qr/Expecting closing bracket/,
        'Parser details preserved';

    unlike $body, qr/\x1b/,
        'ANSI escape codes removed';

    unlike $body, qr/Parser\.parseError/,
        'Parser stacktrace removed';

    unlike $body, qr/at async/,
        'Puppeteer stacktrace removed';

    unlike $body, qr{/home/test/},
        'Internal filesystem paths removed';
}

# Integration test with real Mermaid CLI

{
    open my $fh, '<', 't/example.mmd' or die $!;
    my $source = join '', <$fh>;
    close $fh;

    my $r = request($source);
    my %headers = @{$r->[1]};

    is $r->[0], 200, 'Successful render';

    is $headers{'Content-Type'}, 'image/svg+xml',
        'Correct SVG content type';

    is $headers{'Cache-Control'}, 'no-store',
        'Caching disabled';

    like $r->[2][0], qr/<svg\b.*<\/svg>/s,
        'SVG document returned';

    like $r->[2][0], qr/Return HTML/,
        'Diagram content preserved';
}

done_testing;
