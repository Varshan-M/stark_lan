import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Pure-Dart mDNS (DNS-SD) responder that advertises a StarkLAN host on
/// `_starklan._tcp.local` over UDP multicast (`224.0.0.251:5353`).
class MdnsAdvertiser {
  /// Creates an [MdnsAdvertiser].
  MdnsAdvertiser({
    required this.deviceId,
    required this.deviceName,
    required this.hostIp,
    required this.port,
    this.serviceType = '_starklan._tcp.local',
  });

  /// Stable host device ID included in the TXT `id=` record.
  final String deviceId;

  /// Human-readable host name included in the TXT `name=` record.
  final String deviceName;

  /// LAN IPv4 address advertised in the A record.
  final String hostIp;

  /// TLS port advertised in the SRV record.
  final int port;

  /// DNS-SD service type.
  final String serviceType;

  static final InternetAddress _mdnsMulticast = InternetAddress('224.0.0.251');
  static const int _mdnsPort = 5353;

  RawDatagramSocket? _socket;

  String get _instanceName {
    final safe = deviceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    return '$safe.$serviceType';
  }

  String get _targetHost => '$deviceId.local';

  /// Starts listening for mDNS queries on `224.0.0.251:5353` and sends an
  /// initial announcement packet. Returns `false` if port `5353` could not be
  /// bound.
  Future<bool> start() async {
    try {
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _mdnsPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
      );
      _socket!.joinMulticast(_mdnsMulticast);
      _socket!.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = _socket?.receive();
        if (datagram == null) return;
        if (_looksLikeStarkLanQuery(datagram.data)) {
          _sendAnnouncement();
        }
      });
      _sendAnnouncement();
      return true;
    } on SocketException {
      return false;
    }
  }

  void _sendAnnouncement() {
    final packet = buildAnnouncementPacket();
    _socket?.send(packet, _mdnsMulticast, _mdnsPort);
  }

  bool _looksLikeStarkLanQuery(Uint8List data) {
    if (data.length < 12) return false;
    // Standard DNS query header: QR bit (bit 7 of byte 2) is 0.
    if ((data[2] & 0x80) != 0) return false;
    final text = String.fromCharCodes(data.where((b) => b >= 32 && b < 127));
    return text.contains('starklan') || text.contains(deviceId);
  }

  /// Builds a DNS-SD mDNS response packet containing PTR, SRV, TXT, and A
  /// records for this StarkLAN host.
  Uint8List buildAnnouncementPacket({int ttlSeconds = 120}) {
    final out = BytesBuilder(copy: false);

    // DNS Header: ID=0, Flags=0x8400 (Response, Authoritative), QD=0, AN=4, NS=0, AR=0
    out.add(<int>[
      0x00,
      0x00,
      0x84,
      0x00,
      0x00,
      0x00,
      0x00,
      0x04,
      0x00,
      0x00,
      0x00,
      0x00
    ]);

    // 1. PTR: _starklan._tcp.local -> <instance>
    _writeName(out, serviceType);
    _writeUint16(out, 12); // PTR
    _writeUint16(out, 0x0001); // IN
    _writeUint32(out, ttlSeconds);
    final ptrData = BytesBuilder(copy: false);
    _writeName(ptrData, _instanceName);
    final ptrBytes = ptrData.takeBytes();
    _writeUint16(out, ptrBytes.length);
    out.add(ptrBytes);

    // 2. SRV: <instance> -> host:port
    _writeName(out, _instanceName);
    _writeUint16(out, 33); // SRV
    _writeUint16(out, 0x8001); // IN + cache flush
    _writeUint32(out, ttlSeconds);
    final srvData = BytesBuilder(copy: false);
    _writeUint16(srvData, 0); // priority
    _writeUint16(srvData, 0); // weight
    _writeUint16(srvData, port);
    _writeName(srvData, _targetHost);
    final srvBytes = srvData.takeBytes();
    _writeUint16(out, srvBytes.length);
    out.add(srvBytes);

    // 3. TXT: <instance> -> id=..., name=...
    _writeName(out, _instanceName);
    _writeUint16(out, 16); // TXT
    _writeUint16(out, 0x8001);
    _writeUint32(out, ttlSeconds);
    final txtData = BytesBuilder(copy: false);
    _writeTxtEntry(txtData, 'id=$deviceId');
    _writeTxtEntry(txtData, 'name=$deviceName');
    final txtBytes = txtData.takeBytes();
    _writeUint16(out, txtBytes.length);
    out.add(txtBytes);

    // 4. A: <targetHost> -> hostIp
    _writeName(out, _targetHost);
    _writeUint16(out, 1); // A
    _writeUint16(out, 0x8001);
    _writeUint32(out, ttlSeconds);
    final ipParts = InternetAddress(hostIp).rawAddress;
    _writeUint16(out, ipParts.length);
    out.add(ipParts);

    return out.takeBytes();
  }

  void _writeName(BytesBuilder out, String domain) {
    for (final label in domain.split('.')) {
      if (label.isEmpty) continue;
      final bytes = utf8.encode(label);
      out.addByte(bytes.length);
      out.add(bytes);
    }
    out.addByte(0);
  }

  void _writeTxtEntry(BytesBuilder out, String entry) {
    final bytes = utf8.encode(entry);
    final len = bytes.length > 255 ? 255 : bytes.length;
    out.addByte(len);
    out.add(bytes.sublist(0, len));
  }

  void _writeUint16(BytesBuilder out, int value) {
    out.addByte((value >> 8) & 0xff);
    out.addByte(value & 0xff);
  }

  void _writeUint32(BytesBuilder out, int value) {
    out.addByte((value >> 24) & 0xff);
    out.addByte((value >> 16) & 0xff);
    out.addByte((value >> 8) & 0xff);
    out.addByte(value & 0xff);
  }

  /// Stops listening on UDP port `5353`.
  Future<void> stop() async {
    _socket?.close();
    _socket = null;
  }
}
