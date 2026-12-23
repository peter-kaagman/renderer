use strict;
use warnings;
use lib 'lib';
use Renderer::Mermaid;

sub reply {
    my ($code, $body, @headers) = @_;
    return [$code, ['Content-Type' => ($code == 200 ? 'image/svg+xml' : 'text/plain; charset=utf-8'),
        'Cache-Control' => 'no-store', @headers], [$body]];
}

my $app = sub {
    my ($env) = @_;
    return reply(404, 'Not found') unless $env->{PATH_INFO} eq '/render/mermaid';
    return reply(405, 'POST required', Allow => 'POST') unless $env->{REQUEST_METHOD} eq 'POST';
    return reply(415, 'Expected text/plain') unless ($env->{CONTENT_TYPE} // '') =~ m{^text/plain(?:;|$)}i;
    my $length = $env->{CONTENT_LENGTH} // '';
    return reply(411, 'Content-Length required') unless $length =~ /\A[0-9]+\z/;
    return reply(413, 'Diagram too large') if $length > 65536;
    my $source = '';
    while (length($source) < $length) {
        my $n = $env->{'psgi.input'}->read(my $chunk, $length - length($source));
        return reply(400, 'Incomplete request') unless $n;
        $source .= $chunk;
    }
    
    return reply(400, 'Empty diagram') unless $source =~ /\S/;

    my $result = eval { Renderer::Mermaid::render($source) };

    if (my $err = $@) {
        warn $err;
        return reply(500, 'Internal server error');
    }

    return reply(200, $result->{svg}) if $result->{success};

    my %status = (
        syntax   => 422,
        renderer => 502,
        timeout  => 504,
    );

    return reply(
        $status{$result->{error}} // 500,
        $result->{message}
    );
};
