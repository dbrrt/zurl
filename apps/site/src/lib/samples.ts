import { version } from "./version";
import { releases } from "./downloads";

export const installCommand = `git clone https://github.com/dbrrt/zurl.git
cd zurl
zig build -Doptimize=ReleaseSafe`;

export const fetchCommand = "zurl http://127.0.0.1:8080/a/b?x=1";

export const fetchBody = "hi";

export const chunkedCommand = "zurl http://127.0.0.1:8080/";

export const chunkedBody = "wiki";

export const statusCommand = "zurl http://127.0.0.1:8080/missing";

export const statusBody = "no";

export const grpcCommand = "zurl --grpc http://127.0.0.1:8080/Greeter/SayHello";

export const grpcBody = "Hello, World!";

export const grpcFileCommand = `zurl --grpc \\
  --grpc-body @msg.pb \\
  http://127.0.0.1:8080/Greeter/SayHello`;

// Field 1, a string, set to World.
export const grpcMessage = `// name: World
0a 05 57 6f 72 6c 64`;

export const requestSample = `GET /a HTTP/1.1
Host: example.com
User-Agent: zurl/${version}
Accept: */*`;

export const flagsHelp = `zurl [--help] [--version] [--grpc] [--grpc-body FILE] [--] URL

  --help       show this help and exit
  --version    print the version and exit
  --grpc       one unary gRPC call over cleartext HTTP/2
  --grpc-body  protobuf message from FILE, @FILE, or -
  --           end of options
  URL          one http or https address`;

export const exitLines = ` 0
 1  zurl: unsupported scheme: …
    zurl: out of memory
    zurl: grpc requires cleartext http
 2  zurl: no URL
    zurl: extra argument
    zurl: unknown option: …
    zurl: --grpc-body requires a file
    zurl: --grpc-body requires --grpc
 3  zurl: malformed URL
    zurl: authentication in the URL is not supported
    zurl: grpc path must be /Service/Method
 6  zurl: could not resolve host
 7  zurl: could not connect
22  zurl: grpc status …
23  zurl: write error
26  zurl: failed to read payload
35  zurl: TLS handshake failed
56  zurl: transfer closed early
    zurl: grpc response had no status
    zurl: grpc message is too long
60  zurl: certificate verify failed`;

export const versionCommand = "zurl --version";

export const versionLine = `zurl ${version}`;

const releaseBase = `${releases}/download/v${version}`;

export const installTabs = [
  {
    id: "macos",
    label: "macOS",
    shell: "Shell",
    command: `arch=$(uname -m | sed s/arm64/aarch64/)
file=zurl-${version}-$arch-macos.tar.gz
curl -LO ${releaseBase}/$file
curl -LO ${releaseBase}/SHA256SUMS
shasum -a 256 -c SHA256SUMS --ignore-missing
tar -xzf $file`,
  },
  {
    id: "linux",
    label: "Linux",
    shell: "Shell",
    command: `arch=$(uname -m)
file=zurl-${version}-$arch-linux.tar.gz
curl -LO ${releaseBase}/$file
curl -LO ${releaseBase}/SHA256SUMS
sha256sum -c SHA256SUMS --ignore-missing
tar -xzf $file`,
  },
  {
    id: "windows",
    label: "Windows",
    shell: "PowerShell",
    command: `$file = "zurl-${version}-x86_64-windows.zip"
Invoke-WebRequest ${releaseBase}/$file -OutFile $file
Invoke-WebRequest ${releaseBase}/SHA256SUMS -OutFile SHA256SUMS
(Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
Select-String $file SHA256SUMS
Expand-Archive $file -DestinationPath .`,
  },
  { id: "source", label: "Source", shell: "Shell", command: installCommand },
];
