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
