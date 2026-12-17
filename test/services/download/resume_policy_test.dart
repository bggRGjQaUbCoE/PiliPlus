import 'package:PiliPlus/services/download/resume_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decideResume', () {
    test('本地有数据 + 200 → 截断重写（服务端忽略 Range）', () {
      expect(
        decideResume(
          statusCode: 200,
          received: 1024,
          contentLength: 4096,
          contentRange: null,
        ),
        ResumeDecision.truncateAndWrite,
      );
    });

    test('本地有数据 + 206 → 追加剩余分片', () {
      expect(
        decideResume(
          statusCode: 206,
          received: 1024,
          contentLength: 3072,
          contentRange: 'bytes 1024-4095/4096',
        ),
        ResumeDecision.append,
      );
    });

    test('本地为空 + 200 → 从头写', () {
      expect(
        decideResume(
          statusCode: 200,
          received: 0,
          contentLength: 4096,
          contentRange: null,
        ),
        ResumeDecision.append,
      );
    });

    test('本地为空 + 206 → 从头写', () {
      expect(
        decideResume(
          statusCode: 206,
          received: 0,
          contentLength: 4096,
          contentRange: 'bytes 0-4095/4096',
        ),
        ResumeDecision.append,
      );
    });

    test('416 且 bytes */N 的 N == 本地长度 → 已完成', () {
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: 0,
          contentRange: 'bytes */4096',
        ),
        ResumeDecision.complete,
      );
    });

    test('416 且 bytes */N 的 N != 本地长度 → 失败', () {
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: 0,
          contentRange: 'bytes */8192',
        ),
        ResumeDecision.fail,
      );
    });

    test('其他状态码 → 失败', () {
      expect(
        decideResume(
          statusCode: 500,
          received: 1024,
          contentLength: null,
          contentRange: null,
        ),
        ResumeDecision.fail,
      );
      expect(
        decideResume(
          statusCode: 404,
          received: 0,
          contentLength: null,
          contentRange: null,
        ),
        ResumeDecision.fail,
      );
    });

    test('206 且 Content-Range start 与本地长度不符 → 失败', () {
      expect(
        decideResume(
          statusCode: 206,
          received: 1024,
          contentLength: 4096,
          contentRange: 'bytes 0-4095/4096',
        ),
        ResumeDecision.fail,
      );
      expect(
        decideResume(
          statusCode: 206,
          received: 0,
          contentLength: 3072,
          contentRange: 'bytes 1024-4095/4096',
        ),
        ResumeDecision.fail,
      );
    });

    test('206 且 Content-Range 非标准格式时不据此判失败', () {
      expect(
        decideResume(
          statusCode: 206,
          received: 1024,
          contentLength: 3072,
          contentRange: 'bytes */4096',
        ),
        ResumeDecision.append,
      );
    });

    test('缺 contentLength（-1/未知）时 206 仍追加', () {
      expect(
        decideResume(
          statusCode: 206,
          received: 1024,
          contentLength: null,
          contentRange: null,
        ),
        ResumeDecision.append,
      );
    });

    test('416 且无 contentRange 时，contentLength == 本地长度也不算完成', () {
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: 4096,
          contentRange: null,
        ),
        ResumeDecision.fail,
      );
    });

    test('416 且无 contentRange 时，contentLength != 本地长度 → 失败', () {
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: 18,
          contentRange: null,
        ),
        ResumeDecision.fail,
      );
    });

    test('非法 contentRange → 失败', () {
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: null,
          contentRange: 'bytes 0-4095/4096',
        ),
        ResumeDecision.fail,
      );
      expect(
        decideResume(
          statusCode: 416,
          received: 4096,
          contentLength: null,
          contentRange: null,
        ),
        ResumeDecision.fail,
      );
    });
  });
}
