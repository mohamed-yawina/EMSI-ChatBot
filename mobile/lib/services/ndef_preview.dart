import 'dart:convert';

/// Displays untrusted NDEF payloads as inert text, with a bounded preview.
String ndefPreview(List<int> type, List<int> payload, {required bool wellKnown}) {
  if (wellKnown && type.length == 1 && type.first == 0x54 && payload.isNotEmpty) {
    final offset = 1 + (payload.first & 0x3f);
    if ((payload.first & 0x80) == 0 && offset <= payload.length) {
      return utf8.decode(payload.skip(offset).take(512).toList(), allowMalformed: true);
    }
  }
  if (wellKnown && type.length == 1 && type.first == 0x55 && payload.isNotEmpty) {
    const prefixes = ['', 'http://www.', 'https://www.', 'http://', 'https://', 'tel:', 'mailto:', 'ftp://anonymous:anonymous@', 'ftp://ftp.', 'ftps://', 'sftp://', 'smb://', 'nfs://', 'ftp://', 'dav://', 'news:', 'telnet://', 'imap:', 'rtsp://', 'urn:', 'pop:', 'sip:', 'sips:', 'tftp:', 'btspp://', 'btl2cap://', 'btgoep://', 'tcpobex://', 'irdaobex://', 'file://', 'urn:epc:id:', 'urn:epc:tag:', 'urn:epc:pat:', 'urn:epc:raw:', 'urn:epc:', 'urn:nfc:'];
    if (payload.first < prefixes.length) {
      return '${prefixes[payload.first]}${utf8.decode(payload.skip(1).take(512).toList(), allowMalformed: true)}';
    }
  }
  return 'Hex : ${payload.take(128).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ')}${payload.length > 128 ? ' …' : ''}';
}

/// Web NFC separates text language/encoding and URL headers from the payload.
/// Display only bounded inert text or bytes, without opening links.
String webNdefPreview(String recordType, List<int> bytes, {String? encoding, bool truncated = false}) {
  final limited = bytes.take(512).toList(growable: false);
  final suffix = truncated || bytes.length > limited.length ? ' …' : '';
  if (recordType == 'url' || recordType == 'absolute-url') {
    return '${utf8.decode(limited, allowMalformed: true)}$suffix';
  }
  if (recordType == 'text') {
    final codec = (encoding ?? 'utf-8').toLowerCase();
    if (codec == 'utf-8') return '${utf8.decode(limited, allowMalformed: true)}$suffix';
    if (codec == 'utf-16' || codec == 'utf-16le' || codec == 'utf-16be') {
      var littleEndian = codec != 'utf-16be';
      var start = 0;
      if (limited.length >= 2) {
        if (limited[0] == 0xff && limited[1] == 0xfe) { littleEndian = true; start = 2; }
        if (limited[0] == 0xfe && limited[1] == 0xff) { littleEndian = false; start = 2; }
      }
      return '${String.fromCharCodes([
        for (var i = start; i + 1 < limited.length; i += 2)
          littleEndian ? limited[i] | (limited[i + 1] << 8) : (limited[i] << 8) | limited[i + 1],
      ])}$suffix';
    }
  }
  return 'Hex : ${limited.take(128).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ')}${truncated || bytes.length > 128 ? ' …' : ''}';
}
