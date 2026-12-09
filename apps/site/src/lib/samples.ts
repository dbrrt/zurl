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

export const grpcFileCommand =
  "zurl --grpc --grpc-body @msg.pb http://127.0.0.1:8080/Greeter/SayHello";

export const requestSample = `GET /a HTTP/1.1
Host: example.com
User-Agent: zurl/0.0.0
Accept: */*`;

export const versionCommand = "zurl --version";

export const versionLine = "zurl 0.0.0";
