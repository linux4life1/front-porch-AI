// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import "package:flutter_test/flutter_test.dart";

import "package:front_porch_ai/services/backporch/backporch.dart";

BackporchUser _user({
  bool verified = true, bool known = true, String? pendingEmail, String role = "USER", String id = "u1",
}) => BackporchUser(
  id: id, email: "a@b.c", displayName: "Tester", role: role, ageVerified: true, emailVerified: verified, emailVerifiedKnown: known, nsfwEnabled: false, acceptedPolicyVersion: "1.0",
  twoFactorEnabled: false, pendingEmail: pendingEmail,
);

void main() {
  test(
    "the comment gate is fail-closed: guest, unverified or pending cannot comment", () {
      expect(stoopCanComment(null), isFalse);
      expect(stoopCanComment(_user(verified: false)), isFalse);
      expect(stoopCanComment(_user(pendingEmail: "new@b.c")), isFalse);
      // Accepting the AUP is not a substitute for emailVerified.
      expect(stoopCanComment(_user()), isTrue);
    },
  );

  test("omitted emailVerified cannot comment (unlike report)", () {
    final omitted = BackporchUser.fromJson({
      "id": "u1", "email": "a@b.c", "displayName": "Tester", "role": "USER", "ageVerified": true, "nsfwEnabled": false, "acceptedPolicyVersion": "1.0", "twoFactorEnabled": false,
    });
    expect(omitted.emailVerified, isTrue);
    expect(omitted.emailVerifiedKnown, isFalse);
    expect(stoopCanComment(omitted), isFalse);
    expect(stoopCanReport(omitted), isTrue);
  });

  test("comment and reply JSON never carry email", () {
    final c = StoopComment(
      id: "c1", cardId: "card1", authorId: "u1", displayName: "Tester", createdAt: DateTime.utc(2026, 8, 17, 12), body: "hello",
    );
    final json = c.toJson();
    expect(json.containsKey("email"), isFalse);
    expect(json.containsKey("emailVerified"), isFalse);
    expect(
      json.keys, containsAll([
        "id", "authorId", "displayName", "createdAt", "body", "deleted",
      ]),
    );

    final withReply = StoopComment(
      id: "c1", cardId: "card1", authorId: "u2", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 12), body: "hello", reply: StoopCommentReply(
        authorId: "u1", displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 12, 1), body: "thanks",
      ),
    );
    final replyJson = withReply.toJson();
    expect(replyJson.containsKey("email"), isFalse);
    expect(replyJson.containsKey("emailVerified"), isFalse);
    final reply = replyJson["reply"] as Map<String, dynamic>;
    expect(reply.containsKey("email"), isFalse);
    expect(reply.containsKey("emailVerified"), isFalse);
    expect(
      reply.keys, containsAll(["authorId", "displayName", "createdAt", "body", "deleted"]),
    );
  });

  test("commentsEnabled defaults off and is fail-closed", () {
    final omitted = StoopCardDetail.fromJson({
      "id": "c1", "name": "Misty", "summary": "x", "type": "SOLO",
    });
    expect(omitted.commentsEnabled, isFalse);
    final on = StoopCardDetail.fromJson({
      "id": "c1", "name": "Misty", "summary": "x", "type": "GROUP", "commentsEnabled": true,
    });
    expect(on.commentsEnabled, isTrue);
    final world = StoopCardDetail.fromJson({
      "id": "w1", "name": "Place", "summary": "x", "type": "WORLD",
    });
    expect(world.commentsEnabled, isFalse);
  });

  test("comment JSON may carry public gold/blue verification", () {
    final c = StoopComment.fromJson({
      "id": "c1", "cardId": "card1", "authorId": "u1", "displayName": "SosukeAizen", "verification": "gold", "createdAt": "2026-08-17T12:00:00.000Z", "body": "hello", "reply": {
        "authorId": "u2", "displayName": "NemoIRL", "verification": "blue", "createdAt": "2026-08-17T12:01:00.000Z", "body": "hey", "deleted": false,
      },
    });
    expect(c.verification, "gold");
    expect(c.reply!.verification, "blue");
    expect(c.toJson()["verification"], "gold");
    expect((c.toJson()["reply"] as Map)["verification"], "blue");
    expect(c.toJson().containsKey("email"), isFalse);
  });

  test("stoopCanReplyToComment is owner-only and one-level", () {
    final owner = _user(id: "owner");
    final visitor = _user(id: "vis");
    final author = _user(id: "ada");
    final unverified = _user(id: "owner", verified: false);
    final parent = StoopComment(
      id: "c1", cardId: "card1", authorId: author.id, displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 12), body: "hello",
    );
    expect(
      stoopCanReplyToComment(
        comment: parent, user: owner, cardOwnerId: owner.id,
      ), isTrue,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent, user: visitor, cardOwnerId: owner.id,
      ), isFalse,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent, user: author, cardOwnerId: owner.id,
      ), isFalse,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent, user: unverified, cardOwnerId: owner.id,
      ), isFalse,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent.copyWith(
          reply: StoopCommentReply(
            authorId: "owner", displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 12, 1), body: "thanks",
          ),
        ), user: owner, cardOwnerId: owner.id,
      ), isFalse,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent.copyWith(
          reply: StoopCommentReply(
            authorId: "owner", displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 12, 1), body: "", deleted: true,
          ),
        ), user: owner, cardOwnerId: owner.id,
      ), isTrue,
    );
    final ownTop = StoopComment(
      id: "mine", cardId: "card1", authorId: owner.id, displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 12), body: "my row",
    );
    expect(
      stoopCanReplyToComment(
        comment: ownTop, user: owner, cardOwnerId: owner.id,
      ), isFalse,
    );
    expect(
      stoopCanReplyToComment(
        comment: parent.copyWith(deleted: true, body: ""), user: owner, cardOwnerId: owner.id,
      ), isFalse,
    );
  });

  test(
    "createReply fail-closed: unverified 403, non-owner 403, one reply 409", () async {
      final owner = _user(id: "owner");
      final visitor = _user(id: "vis");
      final unverified = _user(id: "owner", verified: false);
      final parent = StoopComment(
        id: "c1", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "hello",
      );
      final client = MemoryStoopCommentsClient(
        seed: [parent], now: () => DateTime.utc(2026, 8, 17, 12),
      );

      try {
        await client.createReply(
          cardId: "card1", commentId: "c1", body: "thanks", author: unverified, cardOwnerId: owner.id,
        );
        fail("expected 403");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 403);
        expect(e.code, "email_not_verified");
      }

      try {
        await client.createReply(
          cardId: "card1", commentId: "c1", body: "thanks", author: visitor, cardOwnerId: owner.id,
        );
        fail("expected 403");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 403);
        expect(e.code, "not_card_owner");
      }

      final created = await client.createReply(
        cardId: "card1", commentId: "c1", body: "thanks", author: owner, cardOwnerId: owner.id,
      );
      expect(created.reply?.body, "thanks");
      expect(created.reply?.authorId, owner.id);

      try {
        await client.createReply(
          cardId: "card1", commentId: "c1", body: "second", author: owner, cardOwnerId: owner.id,
        );
        fail("expected 409");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 409);
        expect(e.code, "reply_exists");
      }
    },
  );

  test(
    "createReply rejects links and reports cannot target own reply", () async {
      final owner = _user(id: "owner");
      final visitor = _user(id: "vis");
      final parent = StoopComment(
        id: "c1", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "hello",
      );
      final client = MemoryStoopCommentsClient(
        seed: [parent], now: () => DateTime.utc(2026, 8, 17, 12),
      );
      try {
        await client.createReply(
          cardId: "card1", commentId: "c1",
          body: "see https://example.com",
          author: owner, cardOwnerId: owner.id,
        );
        fail("expected 400");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 400);
        expect(e.code, "no_links");
      }
      await client.createReply(
        cardId: "card1", commentId: "c1", body: "thanks", author: owner, cardOwnerId: owner.id,
      );
      try {
        await client.reportReply(
          cardId: "card1", commentId: "c1", actor: owner, category: "OTHER", reason: "nope",
        );
        fail("expected 403");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 403);
        expect(e.code, "cannot_report_own");
      }
      await client.reportReply(
        cardId: "card1", commentId: "c1", actor: visitor, category: "OTHER", reason: "spam",
      );
    },
  );

  test(
    "create payload has no asOwner/role/isCreator/parentId; createReply is separate", () async {
      final author = _user(id: "ada");
      final owner = _user(id: "owner");
      final client = MemoryStoopCommentsClient(
        now: () => DateTime.utc(2026, 8, 17, 12),
      );
      await client.create(cardId: "card1", body: "hello porch", author: author);
      final create = client.lastCreatePayload!;
      for (final banned in ["asOwner", "role", "isCreator", "parentId"]) {
        expect(create.containsKey(banned), isFalse, reason: banned);
      }
      expect(create["cardId"], "card1");
      expect(create["body"], "hello porch");
      expect(create["authorId"], author.id);
      expect(client.lastCreateReplyPayload, isNull);

      final created = client.items.single;
      await client.createReply(
        cardId: "card1", commentId: created.id, body: "thanks Ada", author: owner, cardOwnerId: owner.id,
      );
      expect(client.lastCreateReplyPayload, isNotNull);
      final reply = client.lastCreateReplyPayload!;
      for (final banned in ["asOwner", "role", "isCreator", "parentId"]) {
        expect(reply.containsKey(banned), isFalse, reason: banned);
      }
      expect(reply["commentId"], created.id);
      expect(reply["body"], "thanks Ada");
      expect(reply["authorId"], owner.id);
      // create() was not reused — reply is a nested field, not a parentId create.
      expect(client.items, hasLength(1));
      expect(client.items.single.reply?.body, "thanks Ada");
    },
  );

  test(
    "createReply replaces a tombstoned reply but refuses a deleted parent", () async {
      final owner = _user(id: "owner");
      final client = MemoryStoopCommentsClient(
        seed: [
          StoopComment(
            id: "c1", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "hello", reply: StoopCommentReply(
              authorId: "owner", displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 11, 30), body: "", deleted: true,
            ),
          ), StoopComment(
            id: "c2", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "", deleted: true,
          ),
        ], now: () => DateTime.utc(2026, 8, 17, 12),
      );
      final updated = await client.createReply(
        cardId: "card1", commentId: "c1", body: "new reply", author: owner, cardOwnerId: owner.id,
      );
      expect(updated.reply?.deleted, isFalse);
      expect(updated.reply?.body, "new reply");

      try {
        await client.createReply(
          cardId: "card1", commentId: "c2", body: "thanks", author: owner, cardOwnerId: owner.id,
        );
        fail("expected 403");
      } on BackporchApiException catch (e) {
        expect(e.statusCode, 403);
        expect(e.code, "comment_deleted");
        expect(e.code, isNot("email_not_verified"));
      }
      // Nothing new was added, and no reply was glued onto the tombstone.
      expect(client.items, hasLength(2));
      final gone = client.items.firstWhere((c) => c.id == "c2");
      expect(gone.deleted, isTrue);
      expect(gone.reply, isNull);
    },
  );

  test("rejects url schemes, mailto, www and protocol-relative urls", () {
    const holds = [
      "see https://example.com",
      "see http://example.com",
      "see www.example.com", "mail me mailto:evil@x.com",
      "img //cdn.evil.com/x",
      "open file:///tmp/x",
      "javascript:alert(1)", "data:text/html,hi",
      "open tg://resolve?domain=x",
      "whatsapp://send?phone=15551212",
      // A zero-width space inside the scheme does not hide the link.
      "see https:\u200b//example.com",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects bare hosts and invite hosts", () {
    const holds = [
      "see example.com/x", "go to example.com", "join discord.gg/abc", "join discord.gg", "join t.me", "go to bit.ly", "see localhost/invite",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects dotted, hex and short IPv4", () {
    const holds = [
      "go to 203.0.113.9", "203.0.113.9/invite", "0xCB007109", "127.1",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects every IPv6 spelling", () {
    const holds = [
      "meet at 2001:db8::1", "2001:db8::1", "::1", "see [2001:db8::1]/x", "[2001:db8::1]/invite",
      "ftp://[2001:db8::1]/",
      "ftp://[2001:db8::1]/invite",
      "https://[2001:db8::1]/invite",
      "ws://[2001:db8::1]/chat",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects unicode look-alike dots and Cyrillic IDN hosts", () {
    const holds = [
      "go to example\u3002com", "example\uff61com", "go to example\uff0ecom", "go to example\ufe52com", "go to example\u30fbcom", "go to example\u00b7com", "go to example\u02d9com", "see пример.рф",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects percent-encoded, nested-percent and control-char dots", () {
    const holds = [
      "go to example%2ecom", "example%2Ecom", "example%2ecom/invite", "go to example%252ecom", "go to example%25252ecom", "go to example%2525252ecom", "example%2525252ecom",
      "example%2525252ecom/invite", "go to example%u002ecom", "example%00.com", "example\u0000.com",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects html-entity and backslash-dot hosts", () {
    const holds = [
      "go to example&#46;com", "go to example&period;com", "example&#046;com", "example&#00046;com", "example&#x02e;com", "example&#x0002E;com", "example&#46com", "example&periodcom",
      "example&Dot;com", "example&#x3002;com", r"example\.com", "maps:q=x",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("rejects schemes without a slash-slash pair", () {
    const holds = [
      "tel:+15551212", "sms:5551234", "magnet:?dn=hello", "skype:user99", "bitcoin:1", "geo:1,2", "callto:user", "whatsapp:send", "maps:q=x", "line:msg",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isTrue, reason: body);
    }
  });

  test("prose that is not a link", () {
    const holds = [
      "see: the porch", "note: bring chairs", "meet at 10:30:45", "just a thought about 3.14 and ok.",
    ];
    for (final body in holds) {
      expect(stoopCommentBodyHasLink(body), isFalse, reason: body);
    }
  });

  test("1000 cap is unchanged", () {
    expect(kStoopCommentMaxLength, 1000);
  });

  test(
    "create rejects every link body with no_links and stores nothing", () async {
      final author = _user(id: "ada");
      const holds = [
        "meet at 2001:db8::1", "[2001:db8::1]/invite",
        "ftp://[2001:db8::1]/invite",
        "2001:db8::1", "::1",
        "ws://[2001:db8::1]/chat",
        "see пример.рф", "go to example\uff0ecom", "see [2001:db8::1]/x",
        "ftp://[2001:db8::1]/",
        "go to example\u3002com", "example\uff61com", "go to example\ufe52com", "go to example\u30fbcom", "go to example\u00b7com", "tel:+15551212", "sms:5551234", "magnet:?dn=hello", "skype:user99",
        "bitcoin:1", "geo:1,2", "go to example%2ecom", "example%2Ecom", "example%2ecom/invite", "go to example%252ecom", "go to example%25252ecom", "example\u0000.com", "callto:user", "whatsapp:send",
        "go to example%2525252ecom", "example%2525252ecom", "example%2525252ecom/invite", "example%00.com", "go to example&#46;com", "go to example&period;com", "go to example%u002ecom",
        "go to example\u02d9com", "example&#046;com", "example&#00046;com", "example&#x02e;com", "example&#x0002E;com", "example&#46com", "example&periodcom", "example&Dot;com", "example&#x3002;com",
        r"example\.com", "maps:q=x",
      ];
      for (final body in holds) {
        final client = MemoryStoopCommentsClient(
          now: () => DateTime.utc(2026, 8, 17, 12),
        );
        try {
          await client.create(cardId: "card1", body: body, author: author);
          fail("expected 400 for $body");
        } on BackporchApiException catch (e) {
          expect(e.statusCode, 400, reason: body);
          expect(e.code, "no_links", reason: body);
        }
        expect(client.items, isEmpty, reason: body);
      }
    },
  );

  test("create allows decimal and clock-time prose", () async {
    final author = _user(id: "ada");
    final client = MemoryStoopCommentsClient(
      now: () => DateTime.utc(2026, 8, 17, 12),
    );
    await client.create(
      cardId: "card1", body: "just a thought about 3.14 and ok.", author: author,
    );
    await client.create(
      cardId: "card1", body: "meet at 10:30:45", author: author,
    );
    await client.create(
      cardId: "card1", body: "see: the porch", author: author,
    );
    await client.create(
      cardId: "card1", body: "note: bring chairs", author: author,
    );
    expect(client.items, hasLength(4));
  });

  test(
    "create refuses when the card map omits the card or says false", () async {
      final author = _user(id: "ada");
      for (final map in [
        const <String, bool>{}, const {"card1": false},
      ]) {
        final client = MemoryStoopCommentsClient(
          commentsEnabled: map, now: () => DateTime.utc(2026, 8, 17, 12),
        );
        try {
          await client.create(
            cardId: "card1", body: "hello porch", author: author,
          );
          fail("expected 403");
        } on BackporchApiException catch (e) {
          expect(e.statusCode, 403);
          expect(e.code, "comments_disabled");
        }
        expect(client.items, isEmpty);
      }
    },
  );

  test("createReply refuses when live kill-switch is off", () async {
    final owner = _user(id: "owner");
    final store = StoopCommentsOptIn()
      ..setPublished("card1", true) ..setLive("card1", false);
    final parent = StoopComment(
      id: "c1", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "hello",
    );
    final client = MemoryStoopCommentsClient(
      seed: [parent], optIn: store, commentsEnabled: const {"card1": true}, now: () => DateTime.utc(2026, 8, 17, 12),
    );
    try {
      await client.createReply(
        cardId: "card1", commentId: "c1", body: "thanks", author: owner, cardOwnerId: owner.id,
      );
      fail("expected 403");
    } on BackporchApiException catch (e) {
      expect(e.statusCode, 403);
      expect(e.code, "comments_disabled");
    }
    expect(client.items.single.reply, isNull);
  });

  test(
    "a tombstoned comment and a tombstoned reply are both still reportable", () async {
      final visitor = _user(id: "vis");
      final client = MemoryStoopCommentsClient(
        seed: [
          StoopComment(
            id: "c1", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "", deleted: true,
          ), StoopComment(
            id: "c2", cardId: "card1", authorId: "ada", displayName: "Ada", createdAt: DateTime.utc(2026, 8, 17, 11), body: "hello", reply: StoopCommentReply(
              authorId: "owner", displayName: "Owner", createdAt: DateTime.utc(2026, 8, 17, 11, 30), body: "", deleted: true,
            ),
          ),
        ],
      );
      // Both tombstones still exist and the visitor is not their author, so every report gate passes: each call must complete rather than throw. Hiding deleted comments from _indexOf would 404 here.
      await expectLater(client.report(cardId: "card1", commentId: "c1", actor: visitor, category: "OTHER", reason: "still spam"), completes);
      await expectLater(client.reportReply(cardId: "card1", commentId: "c2", actor: visitor, category: "OTHER", reason: "still spam"), completes);
    },
  );
}
