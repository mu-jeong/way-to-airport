import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

class CountryEntryLinkGuide {
  final String title;
  final String formatHint;
  final String url;

  const CountryEntryLinkGuide({
    required this.title,
    required this.formatHint,
    required this.url,
  });
}

class PickedLocalDocument {
  final String fileName;
  final String savedPath;

  const PickedLocalDocument({
    required this.fileName,
    required this.savedPath,
  });
}

/// 항공권(탑승권) 이미지 및 국가별 사전입국신고서(PDF / QR 이미지 / 공식 링크) 로컬 보관 서비스
class TravelDocumentService {
  static Future<Directory> _ensureDocDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}travel_docs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 갤러리/파일에서 항공권(모바일 탑승권) 이미지를 선택해 앱 내부 저장소에 영구 복사
  static Future<String?> pickAndSaveBoardingPassImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    final srcPath = picked.path;
    if (srcPath == null || srcPath.isEmpty) return null;

    final dir = await _ensureDocDir();
    final ext = _extractExt(picked.name, fallback: 'jpg');
    final destPath =
        '${dir.path}${Platform.pathSeparator}boarding_pass_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(srcPath).copy(destPath);
    return destPath;
  }

  /// 사전입국신고서 · 전자비자 파일(PDF 문서 또는 QR 캡처 이미지)을 선택해 앱 내부 저장소에 영구 복사
  static Future<PickedLocalDocument?> pickAndSaveEntryFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    final srcPath = picked.path;
    if (srcPath == null || srcPath.isEmpty) return null;

    final dir = await _ensureDocDir();
    final ext = _extractExt(picked.name, fallback: 'pdf');
    final safeBase = picked.name
        .replaceAll(RegExp(r'[^\w가-힣.\-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final destPath =
        '${dir.path}${Platform.pathSeparator}entry_${DateTime.now().millisecondsSinceEpoch}_$safeBase';
    final finalPath = destPath.toLowerCase().endsWith('.$ext')
        ? destPath
        : '$destPath.$ext';

    await File(srcPath).copy(finalPath);
    return PickedLocalDocument(
      fileName: picked.name,
      savedPath: finalPath,
    );
  }

  static Future<void> deleteLocalFileIfExists(String? path) async {
    if (path == null || path.trim().isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// 저장된 PDF 등 문서를 기기 기본 뷰어로 열기
  static Future<String?> openExternalFile(String filePath) async {
    final res = await OpenFilex.open(filePath);
    if (res.type != ResultType.done) {
      return res.message.isNotEmpty ? res.message : '파일을 열 수 있는 뷰어 앱이 없습니다.';
    }
    return null;
  }

  static String _extractExt(String name, {required String fallback}) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return fallback;
    return name.substring(dot + 1).toLowerCase();
  }

  /// 여행 국가 및 목적지에 따른 공식 온라인 사전입국신고서 · 전자비자 안내 (웹 링크/QR vs PDF 안내 포함)
  static List<CountryEntryLinkGuide> resolveCountryGuides({
    required String countryTag,
    required String destination,
  }) {
    final dest = destination.toUpperCase();
    final guides = <CountryEntryLinkGuide>[];

    if (countryTag == '일본' ||
        dest.contains('도쿄') ||
        dest.contains('오사카') ||
        dest.contains('후쿠오카') ||
        dest.contains('삿포로') ||
        dest.contains('나리타') ||
        dest.contains('간사이')) {
      guides.add(
        const CountryEntryLinkGuide(
          title: '일본 Visit Japan Web (입국·세관 QR)',
          formatHint: '웹 링크 접속 또는 발급된 QR 캡처 이미지 저장 권장',
          url: 'https://vjw-lp.digital.go.jp/ko/',
        ),
      );
    }

    if (countryTag == '미주' ||
        dest.contains('뉴욕') ||
        dest.contains('로스앤젤레스') ||
        dest.contains('샌프란시스코') ||
        dest.contains('시애틀') ||
        dest.contains('하와이') ||
        dest.contains('호놀룰루') ||
        dest.contains('괌')) {
      guides.add(
        const CountryEntryLinkGuide(
          title: '미국 ESTA 전자여행허가 공식 조회',
          formatHint: '승인 확인서 PDF 파일 저장 권장',
          url: 'https://esta.cbp.dhs.gov/',
        ),
      );
      if (dest.contains('괌') || dest.contains('사이판')) {
        guides.add(
          const CountryEntryLinkGuide(
            title: '괌 · 사이판 전자세관신고서 (EDF)',
            formatHint: '출국 72시간 전 작성 후 QR · PDF 보관',
            url: 'https://cqa.guam.gov/',
          ),
        );
      }
    }

    if (dest.contains('밴쿠버') || dest.contains('토론토')) {
      guides.add(
        const CountryEntryLinkGuide(
          title: '캐나다 eTA 전자여행허가 공식 안내',
          formatHint: '승인 내역 PDF 또는 이메일 확인 링크 보관',
          url:
              'https://www.canada.ca/en/immigration-refugees-citizenship/services/visit-canada/eta.html',
        ),
      );
    }

    if (countryTag == '동남아' ||
        dest.contains('마닐라') ||
        dest.contains('세부') ||
        dest.contains('보홀') ||
        dest.contains('타이베이') ||
        dest.contains('가오슝') ||
        dest.contains('싱가포르') ||
        dest.contains('쿠알라룸푸르')) {
      if (dest.contains('타이베이') || dest.contains('가오슝') || dest.contains('대만')) {
        guides.add(
          const CountryEntryLinkGuide(
            title: '대만 온라인 입국신고서 (TWAC)',
            formatHint: '출국 3일 전 온라인 제출 후 확인서 PDF · 캡처 보관',
            url: 'https://twac.immigration.gov.tw/',
          ),
        );
      } else if (dest.contains('싱가포르')) {
        guides.add(
          const CountryEntryLinkGuide(
            title: '싱가포르 전자입국신고서 (SG Arrival Card)',
            formatHint: '입국 3일 전 작성 · 확인 PDF 또는 링크 보관',
            url: 'https://eservices.ica.gov.sg/sgarrivalcard/',
          ),
        );
      } else if (dest.contains('쿠알라룸푸르') || dest.contains('코타키나발루')) {
        guides.add(
          const CountryEntryLinkGuide(
            title: '말레이시아 디지털 입국카드 (MDAC)',
            formatHint: '입국 3일 전 등록 후 PDF 확인서 저장 권장',
            url: 'https://imigresen-online.imi.gov.my/mdac/main',
          ),
        );
      } else {
        guides.add(
          const CountryEntryLinkGuide(
            title: '필리핀 eTravel 전자입국신고서',
            formatHint: '출국 72시간 전 등록 후 발급 QR 이미지 저장',
            url: 'https://etravel.gov.ph/',
          ),
        );
        guides.add(
          const CountryEntryLinkGuide(
            title: '대만 온라인 입국신고서 (TWAC)',
            formatHint: '대만 출국 시 온라인 제출 · PDF/캡처 보관',
            url: 'https://twac.immigration.gov.tw/',
          ),
        );
      }
    }

    if (countryTag == '유럽' || dest.contains('런던') || dest.contains('히드로')) {
      guides.add(
        const CountryEntryLinkGuide(
          title: '영국 ETA 전자여행허가 공식 안내',
          formatHint: '영국 입국·환승 시 승인 내역 PDF 보관 권장',
          url: 'https://www.gov.uk/guidance/apply-for-an-electronic-travel-authorisation-eta',
        ),
      );
    }

    guides.add(
      const CountryEntryLinkGuide(
        title: '외교부 국가별 최신 입국허가 · 신고서 규정',
        formatHint: '여행지별 비자·전자입국신고서 의무 여부 확인',
        url: 'https://www.0404.go.kr',
      ),
    );

    return guides;
  }
}
