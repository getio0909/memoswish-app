import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/domain/domain.dart';

import 'frozen/v2_1/domain/entities/card.dart' as v1card;
import 'frozen/v2_1/domain/entities/feed.dart' as v1feed;
import 'frozen/v2_1/domain/entities/feedback.dart' as v1feedback;
import 'frozen/v2_1/domain/entities/server.dart' as v1server;
import 'frozen/v2_10/domain/entities/card.dart' as v10card;
import 'frozen/v2_10/domain/entities/feed.dart' as v10feed;
import 'frozen/v2_10/domain/entities/feedback.dart' as v10feedback;
import 'frozen/v2_10/domain/entities/server.dart' as v10server;
import 'frozen/v2_11/domain/entities/card.dart' as v11card;
import 'frozen/v2_11/domain/entities/feed.dart' as v11feed;
import 'frozen/v2_11/domain/entities/feedback.dart' as v11feedback;
import 'frozen/v2_11/domain/entities/imports.dart' as v11imports;
import 'frozen/v2_11/domain/entities/server.dart' as v11server;
import 'frozen/v2_12/domain/entities/account_lifecycle.dart' as v12account;
import 'frozen/v2_12/domain/entities/card.dart' as v12card;
import 'frozen/v2_12/domain/entities/feed.dart' as v12feed;
import 'frozen/v2_12/domain/entities/feedback.dart' as v12feedback;
import 'frozen/v2_12/domain/entities/imports.dart' as v12imports;
import 'frozen/v2_12/domain/entities/privacy.dart' as v12privacy;
import 'frozen/v2_12/domain/entities/server.dart' as v12server;
import 'frozen/v2_13/domain/entities/account_lifecycle.dart' as v13account;
import 'frozen/v2_13/domain/entities/card.dart' as v13card;
import 'frozen/v2_13/domain/entities/feed.dart' as v13feed;
import 'frozen/v2_13/domain/entities/feedback.dart' as v13feedback;
import 'frozen/v2_13/domain/entities/imports.dart' as v13imports;
import 'frozen/v2_13/domain/entities/privacy.dart' as v13privacy;
import 'frozen/v2_13/domain/entities/server.dart' as v13server;
import 'frozen/v2_14/domain/entities/account_lifecycle.dart' as v14account;
import 'frozen/v2_14/domain/entities/card.dart' as v14card;
import 'frozen/v2_14/domain/entities/feed.dart' as v14feed;
import 'frozen/v2_14/domain/entities/feedback.dart' as v14feedback;
import 'frozen/v2_14/domain/entities/imports.dart' as v14imports;
import 'frozen/v2_14/domain/entities/privacy.dart' as v14privacy;
import 'frozen/v2_14/domain/entities/server.dart' as v14server;
import 'frozen/v2_15/domain/entities/account_lifecycle.dart' as v15account;
import 'frozen/v2_15/domain/entities/card.dart' as v15card;
import 'frozen/v2_15/domain/entities/feed.dart' as v15feed;
import 'frozen/v2_15/domain/entities/feedback.dart' as v15feedback;
import 'frozen/v2_15/domain/entities/imports.dart' as v15imports;
import 'frozen/v2_15/domain/entities/password_lifecycle.dart' as v15password;
import 'frozen/v2_15/domain/entities/privacy.dart' as v15privacy;
import 'frozen/v2_15/domain/entities/server.dart' as v15server;
import 'frozen/v2_16/domain/diagnostics/diagnostic_report.dart' as v16diagnostic;
import 'frozen/v2_16/domain/entities/account_lifecycle.dart' as v16account;
import 'frozen/v2_16/domain/entities/card.dart' as v16card;
import 'frozen/v2_16/domain/entities/feed.dart' as v16feed;
import 'frozen/v2_16/domain/entities/feedback.dart' as v16feedback;
import 'frozen/v2_16/domain/entities/imports.dart' as v16imports;
import 'frozen/v2_16/domain/entities/password_lifecycle.dart' as v16password;
import 'frozen/v2_16/domain/entities/privacy.dart' as v16privacy;
import 'frozen/v2_16/domain/entities/server.dart' as v16server;
import 'frozen/v2_17/domain/diagnostics/diagnostic_report.dart' as v17diagnostic;
import 'frozen/v2_17/domain/entities/account_lifecycle.dart' as v17account;
import 'frozen/v2_17/domain/entities/card.dart' as v17card;
import 'frozen/v2_17/domain/entities/content_lifecycle.dart' as v17content;
import 'frozen/v2_17/domain/entities/feed.dart' as v17feed;
import 'frozen/v2_17/domain/entities/feedback.dart' as v17feedback;
import 'frozen/v2_17/domain/entities/imports.dart' as v17imports;
import 'frozen/v2_17/domain/entities/password_lifecycle.dart' as v17password;
import 'frozen/v2_17/domain/entities/privacy.dart' as v17privacy;
import 'frozen/v2_17/domain/entities/server.dart' as v17server;
import 'frozen/v2_18/domain/diagnostics/diagnostic_report.dart' as v18diagnostic;
import 'frozen/v2_18/domain/entities/account_lifecycle.dart' as v18account;
import 'frozen/v2_18/domain/entities/card.dart' as v18card;
import 'frozen/v2_18/domain/entities/content_lifecycle.dart' as v18content;
import 'frozen/v2_18/domain/entities/feed.dart' as v18feed;
import 'frozen/v2_18/domain/entities/feedback.dart' as v18feedback;
import 'frozen/v2_18/domain/entities/imports.dart' as v18imports;
import 'frozen/v2_18/domain/entities/password_lifecycle.dart' as v18password;
import 'frozen/v2_18/domain/entities/privacy.dart' as v18privacy;
import 'frozen/v2_18/domain/entities/server.dart' as v18server;
import 'frozen/v2_19/domain/diagnostics/diagnostic_report.dart' as v19diagnostic;
import 'frozen/v2_19/domain/entities/access.dart' as v19access;
import 'frozen/v2_19/domain/entities/account_lifecycle.dart' as v19account;
import 'frozen/v2_19/domain/entities/card.dart' as v19card;
import 'frozen/v2_19/domain/entities/content_lifecycle.dart' as v19content;
import 'frozen/v2_19/domain/entities/feed.dart' as v19feed;
import 'frozen/v2_19/domain/entities/feedback.dart' as v19feedback;
import 'frozen/v2_19/domain/entities/imports.dart' as v19imports;
import 'frozen/v2_19/domain/entities/password_lifecycle.dart' as v19password;
import 'frozen/v2_19/domain/entities/privacy.dart' as v19privacy;
import 'frozen/v2_19/domain/entities/server.dart' as v19server;
import 'frozen/v2_2/domain/entities/card.dart' as v2card;
import 'frozen/v2_2/domain/entities/feed.dart' as v2feed;
import 'frozen/v2_2/domain/entities/feedback.dart' as v2feedback;
import 'frozen/v2_2/domain/entities/server.dart' as v2server;
import 'frozen/v2_20/domain/diagnostics/diagnostic_report.dart' as v20diagnostic;
import 'frozen/v2_20/domain/entities/access.dart' as v20access;
import 'frozen/v2_20/domain/entities/account_lifecycle.dart' as v20account;
import 'frozen/v2_20/domain/entities/card.dart' as v20card;
import 'frozen/v2_20/domain/entities/content_lifecycle.dart' as v20content;
import 'frozen/v2_20/domain/entities/feed.dart' as v20feed;
import 'frozen/v2_20/domain/entities/feedback.dart' as v20feedback;
import 'frozen/v2_20/domain/entities/imports.dart' as v20imports;
import 'frozen/v2_20/domain/entities/library.dart' as v20library;
import 'frozen/v2_20/domain/entities/password_lifecycle.dart' as v20password;
import 'frozen/v2_20/domain/entities/privacy.dart' as v20privacy;
import 'frozen/v2_20/domain/entities/server.dart' as v20server;
import 'frozen/v2_21/domain/diagnostics/diagnostic_report.dart' as v21diagnostic;
import 'frozen/v2_21/domain/entities/access.dart' as v21access;
import 'frozen/v2_21/domain/entities/account_lifecycle.dart' as v21account;
import 'frozen/v2_21/domain/entities/card.dart' as v21card;
import 'frozen/v2_21/domain/entities/content_lifecycle.dart' as v21content;
import 'frozen/v2_21/domain/entities/feed.dart' as v21feed;
import 'frozen/v2_21/domain/entities/feedback.dart' as v21feedback;
import 'frozen/v2_21/domain/entities/imports.dart' as v21imports;
import 'frozen/v2_21/domain/entities/library.dart' as v21library;
import 'frozen/v2_21/domain/entities/password_lifecycle.dart' as v21password;
import 'frozen/v2_21/domain/entities/privacy.dart' as v21privacy;
import 'frozen/v2_21/domain/entities/server.dart' as v21server;
import 'frozen/v2_22/domain/diagnostics/diagnostic_report.dart' as v22diagnostic;
import 'frozen/v2_22/domain/entities/access.dart' as v22access;
import 'frozen/v2_22/domain/entities/account_lifecycle.dart' as v22account;
import 'frozen/v2_22/domain/entities/card.dart' as v22card;
import 'frozen/v2_22/domain/entities/content_lifecycle.dart' as v22content;
import 'frozen/v2_22/domain/entities/feed.dart' as v22feed;
import 'frozen/v2_22/domain/entities/feedback.dart' as v22feedback;
import 'frozen/v2_22/domain/entities/imports.dart' as v22imports;
import 'frozen/v2_22/domain/entities/learning_controls.dart' as v22controls;
import 'frozen/v2_22/domain/entities/library.dart' as v22library;
import 'frozen/v2_22/domain/entities/password_lifecycle.dart' as v22password;
import 'frozen/v2_22/domain/entities/privacy.dart' as v22privacy;
import 'frozen/v2_22/domain/entities/server.dart' as v22server;
import 'frozen/v2_3/domain/entities/card.dart' as v3card;
import 'frozen/v2_3/domain/entities/feed.dart' as v3feed;
import 'frozen/v2_3/domain/entities/feedback.dart' as v3feedback;
import 'frozen/v2_3/domain/entities/server.dart' as v3server;
import 'frozen/v2_4/domain/entities/card.dart' as v4card;
import 'frozen/v2_4/domain/entities/feed.dart' as v4feed;
import 'frozen/v2_4/domain/entities/feedback.dart' as v4feedback;
import 'frozen/v2_4/domain/entities/server.dart' as v4server;
import 'frozen/v2_5/domain/entities/card.dart' as v5card;
import 'frozen/v2_5/domain/entities/feed.dart' as v5feed;
import 'frozen/v2_5/domain/entities/feedback.dart' as v5feedback;
import 'frozen/v2_5/domain/entities/server.dart' as v5server;
import 'frozen/v2_6/domain/entities/card.dart' as v6card;
import 'frozen/v2_6/domain/entities/feed.dart' as v6feed;
import 'frozen/v2_6/domain/entities/feedback.dart' as v6feedback;
import 'frozen/v2_6/domain/entities/server.dart' as v6server;
import 'frozen/v2_7/domain/entities/card.dart' as v7card;
import 'frozen/v2_7/domain/entities/feed.dart' as v7feed;
import 'frozen/v2_7/domain/entities/feedback.dart' as v7feedback;
import 'frozen/v2_7/domain/entities/server.dart' as v7server;
import 'frozen/v2_8/domain/entities/card.dart' as v8card;
import 'frozen/v2_8/domain/entities/feed.dart' as v8feed;
import 'frozen/v2_8/domain/entities/feedback.dart' as v8feedback;
import 'frozen/v2_8/domain/entities/server.dart' as v8server;
import 'frozen/v2_9/domain/entities/card.dart' as v9card;
import 'frozen/v2_9/domain/entities/feed.dart' as v9feed;
import 'frozen/v2_9/domain/entities/feedback.dart' as v9feedback;
import 'frozen/v2_9/domain/entities/server.dart' as v9server;

// 冻结源码保持原始字节，来源和 Apache-2.0 署名见 compatibility/README.md 与 manifest。

final consumers = <String, Map<String, Object Function(Map<String, dynamic>)>>{
  '2.1.0': {
    'server-info': (m) => v1server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v1feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v1feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v1card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v1card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v1server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v1server.ApiError.fromJson(m).toJson(),
  },
  '2.2.0': {
    'server-info': (m) => v2server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v2feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v2feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v2card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v2card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v2server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v2server.ApiError.fromJson(m).toJson(),
  },
  '2.3.0': {
    'server-info': (m) => v3server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v3feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v3feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v3card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v3card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v3server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v3server.ApiError.fromJson(m).toJson(),
  },
  '2.4.0': {
    'server-info': (m) => v4server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v4feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v4feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v4card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v4card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v4server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v4server.ApiError.fromJson(m).toJson(),
  },
  '2.5.0': {
    'server-info': (m) => v5server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v5feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v5feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v5card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v5card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v5server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v5server.ApiError.fromJson(m).toJson(),
  },
  '2.6.0': {
    'server-info': (m) => v6server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v6feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v6feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v6card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v6card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v6server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v6server.ApiError.fromJson(m).toJson(),
  },
  '2.7.0': {
    'server-info': (m) => v7server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v7feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v7feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v7card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v7card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v7server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v7server.ApiError.fromJson(m).toJson(),
  },
  '2.8.0': {
    'server-info': (m) => v8server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v8feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v8feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v8card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v8card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v8server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v8server.ApiError.fromJson(m).toJson(),
  },
  '2.9.0': {
    'server-info': (m) => v9server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v9feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v9feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v9card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v9card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v9server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v9server.ApiError.fromJson(m).toJson(),
  },
  '2.10.0': {
    'server-info': (m) => v10server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v10feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v10feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v10card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v10card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v10server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v10server.ApiError.fromJson(m).toJson(),
  },
  '2.11.0': {
    'deck-import-request': (m) => v11imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v11imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v11server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v11feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v11feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v11card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v11card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v11server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v11server.ApiError.fromJson(m).toJson(),
  },
  '2.12.0': {
    'deck-import-request': (m) => v12imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v12imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v12server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v12feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v12feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v12card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v12card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v12server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v12server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v12privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v12privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v12privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v12privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v12account.PersonalAccountExport.fromJson(m).toJson(),
  },
  '2.13.0': {
    'portable-deck-pack': (m) => v13imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v13imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v13imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v13imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v13imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v13server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v13feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v13feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v13card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v13card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v13server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v13server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v13privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v13privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v13privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v13privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v13account.PersonalAccountExport.fromJson(m).toJson(),
  },
  '2.14.0': {
    'explain-request': (m) => v14card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v14card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v14card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v14card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v14card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v14imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v14imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v14imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v14imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v14imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v14server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v14feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v14feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v14card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v14card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v14server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v14server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v14privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v14privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v14privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v14privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v14account.PersonalAccountExport.fromJson(m).toJson(),
  },

  '2.15.0': {
    'password-verification-request': (m) => v15password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v15password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v15password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v15password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v15password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v15password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v15password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v15card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v15card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v15card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v15card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v15card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v15imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v15imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v15imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v15imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v15imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v15server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v15feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v15feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v15card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v15card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v15server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v15server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v15privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v15privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v15privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v15privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v15account.PersonalAccountExport.fromJson(m).toJson(),
  },
  '2.16.0': {
    'password-verification-request': (m) => v16password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v16password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v16password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v16password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v16password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v16password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v16password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v16card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v16card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v16card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v16card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v16card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v16imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v16imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v16imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v16imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v16imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v16server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v16feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v16feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v16card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v16card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v16server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v16server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v16privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v16privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v16privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v16privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v16account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v16diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v16diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
  },
  '2.17.0': {
    'password-verification-request': (m) => v17password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v17password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v17password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v17password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v17password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v17password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v17password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v17card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v17card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v17card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v17card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v17card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v17imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v17imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v17imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v17imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v17imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v17server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v17feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v17feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v17card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v17card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v17server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v17server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v17privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v17privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v17privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v17privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v17account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v17diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v17diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v17content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v17content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v17content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v17content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v17content.StarterDeck.fromJson(m).toJson(),
  },
  '2.18.0': {
    'password-verification-request': (m) => v18password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v18password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v18password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v18password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v18password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v18password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v18password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v18card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v18card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v18card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v18card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v18card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v18imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v18imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v18imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v18imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v18imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v18server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v18feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v18feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v18card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v18card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v18server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v18server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v18privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v18privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v18privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v18privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v18account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v18diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v18diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v18content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v18content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v18content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v18content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v18content.StarterDeck.fromJson(m).toJson(),
  },
  '2.19.0': {
    'access-summary': (m) => v19access.AccessSummary.fromJson(m).toJson(),
    'access-page': (m) => v19access.AccessPage.fromJson(m).toJson(),
    'password-verification-request': (m) => v19password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v19password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v19password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v19password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v19password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v19password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v19password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v19card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v19card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v19card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v19card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v19card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v19imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v19imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v19imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v19imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v19imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v19server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v19feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v19feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v19card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v19card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v19server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v19server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v19privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v19privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v19privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v19privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v19account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v19diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v19diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v19content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v19content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v19content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v19content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v19content.StarterDeck.fromJson(m).toJson(),
  },

  '2.20.0': {
    'access-summary': (m) => v20access.AccessSummary.fromJson(m).toJson(),
    'access-page': (m) => v20access.AccessPage.fromJson(m).toJson(),
    'password-verification-request': (m) => v20password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v20password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v20password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v20password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v20password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v20password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v20password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v20card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v20card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v20card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v20card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v20card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v20imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v20imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v20imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v20imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v20imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v20server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v20feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v20feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v20card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v20card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v20server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v20server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v20privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v20privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v20privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v20privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v20account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v20diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v20diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v20content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v20content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v20content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v20content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v20content.StarterDeck.fromJson(m).toJson(),
    'favorite-command': (m) => v20library.FavoriteCommand.fromJson(m).toJson(),
    'favorite-state': (m) => v20library.FavoriteState.fromJson(m).toJson(),
    'library-query': (m) => v20library.LibraryQuery.fromJson(m).toJson(),
    'library-entry': (m) => v20library.LibraryEntry.fromJson(m).toJson(),
    'library-page': (m) => v20library.LibraryPage.fromJson(m).toJson(),
    'review-history-entry': (m) => v20library.ReviewHistoryEntry.fromJson(m).toJson(),
    'review-history-page': (m) => v20library.ReviewHistoryPage.fromJson(m).toJson(),
    'feedback-receipt': (m) => v20library.FeedbackReceipt.fromJson(m).toJson(),
  },
  '2.21.0': {
    'card-media': (m) => v21card.LearnCard.fromJson(m).toJson(),
    'speech-diagnostic': (m) => v21card.SpeechDiagnostic.fromJson(m).toJson(),
    'bgm-clip': (m) => v21card.BgmClip.fromJson(m).toJson(),
    'access-summary': (m) => v21access.AccessSummary.fromJson(m).toJson(),
    'access-page': (m) => v21access.AccessPage.fromJson(m).toJson(),
    'password-verification-request': (m) => v21password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v21password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v21password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v21password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v21password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v21password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v21password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v21card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v21card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v21card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v21card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v21card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v21imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v21imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v21imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v21imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v21imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v21server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v21feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v21feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v21card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v21card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v21server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v21server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v21privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v21privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v21privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v21privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v21account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v21diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v21diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v21content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v21content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v21content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v21content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v21content.StarterDeck.fromJson(m).toJson(),
    'favorite-command': (m) => v21library.FavoriteCommand.fromJson(m).toJson(),
    'favorite-state': (m) => v21library.FavoriteState.fromJson(m).toJson(),
    'library-query': (m) => v21library.LibraryQuery.fromJson(m).toJson(),
    'library-entry': (m) => v21library.LibraryEntry.fromJson(m).toJson(),
    'library-page': (m) => v21library.LibraryPage.fromJson(m).toJson(),
    'review-history-entry': (m) => v21library.ReviewHistoryEntry.fromJson(m).toJson(),
    'review-history-page': (m) => v21library.ReviewHistoryPage.fromJson(m).toJson(),
    'feedback-receipt': (m) => v21library.FeedbackReceipt.fromJson(m).toJson(),
  },

  '2.22.0': {
    'learner-preferences': (m) => v22controls.LearnerPreferences.fromJson(m).toJson(),
    'retention-command': (m) => v22controls.RetentionCommand.fromJson(m).toJson(),
    'card-control-command': (m) => v22controls.CardControlCommand.fromJson(m).toJson(),
    'learner-card-control': (m) => v22controls.LearnerCardControl.fromJson(m).toJson(),
    'hidden-cards-page': (m) => v22controls.HiddenCardsPage.fromJson(m).toJson(),
    'card-media': (m) => v22card.LearnCard.fromJson(m).toJson(),
    'speech-diagnostic': (m) => v22card.SpeechDiagnostic.fromJson(m).toJson(),
    'bgm-clip': (m) => v22card.BgmClip.fromJson(m).toJson(),
    'access-summary': (m) => v22access.AccessSummary.fromJson(m).toJson(),
    'access-page': (m) => v22access.AccessPage.fromJson(m).toJson(),
    'password-verification-request': (m) => v22password.PasswordVerificationRequest.fromJson(m).toJson(),
    'password-email-request': (m) => v22password.PasswordEmailRequest.fromJson(m).toJson(),
    'password-challenge-request': (m) => v22password.PasswordChallengeRequest.fromJson(m).toJson(),
    'password-reset-request': (m) => v22password.PasswordResetRequest.fromJson(m).toJson(),
    'password-change-request': (m) => v22password.PasswordChangeRequest.fromJson(m).toJson(),
    'password-request-accepted': (m) => v22password.PasswordRequestAccepted.fromJson(m).toJson(),
    'password-status': (m) => v22password.PasswordStatus.fromJson(m).toJson(),
    'explain-request': (m) => v22card.ExplainRequest.fromJson(m).toJson(),
    'explain-operation': (m) => v22card.ExplainOperation.fromJson(m).toJson(),
    'explain-accounting': (m) => v22card.ExplainAccounting.fromJson(m).toJson(),
    'explain-reconcile-request': (m) => v22card.ExplainReconcileRequest.fromJson(m).toJson(),
    'card-explanation': (m) => v22card.CardExplanation.fromJson(m).toJson(),
    'portable-deck-pack': (m) => v22imports.PortableDeckPack.fromJson(m).toJson(),
    'portable-media': (m) => v22imports.PortableMedia.fromJson(m).toJson(),
    'portable-import-request': (m) => v22imports.PortableImportRequest.fromJson(m).toJson(),
    'deck-import-request': (m) => v22imports.DeckImportRequest.fromJson(m).toJson(),
    'apkg-import-request': (m) => v22imports.ApkgImportRequest.fromJson(m).toJson(),
    'server-info': (m) => v22server.ServerInfo.fromJson(m).toJson(),
    'feed-page': (m) => v22feed.FeedPage.fromJson(m).toJson(),
    'feedback-ack': (m) => v22feedback.FeedbackAck.fromJson(m).toJson(),
    'card': (m) => v22card.LearnCard.fromJson(m).toJson(),
    'deck': (m) => v22card.Deck.fromJson(m).toJson(),
    'auth-response': (m) => v22server.AuthResponse.fromJson(m).toJson(),
    'api-error': (m) => v22server.ApiError.fromJson(m).toJson(),
    'privacy-policy': (m) => v22privacy.PrivacyPolicy.fromJson(m).toJson(),
    'privacy-record': (m) => v22privacy.PrivacyRecord.fromJson(m).toJson(),
    'privacy-state': (m) => v22privacy.PrivacyState.fromJson(m).toJson(),
    'privacy-update': (m) => v22privacy.PrivacyUpdate.fromJson(m).toJson(),
    'personal-account-export': (m) => v22account.PersonalAccountExport.fromJson(m).toJson(),
    'diagnostic-report': (m) => v22diagnostic.DiagnosticReport.fromJson(m).toJson(),
    'diagnostic-receipt': (m) => v22diagnostic.DiagnosticReceipt.fromJson(m).toJson(),
    'content-metadata': (m) => v22content.ContentMetadata.fromJson(m).toJson(),
    'content-provenance': (m) => v22content.ContentProvenance.fromJson(m).toJson(),
    'content-report': (m) => v22content.ContentReport.fromJson(m).toJson(),
    'card-revision': (m) => v22content.CardRevision.fromJson(m).toJson(),
    'starter-deck': (m) => v22content.StarterDeck.fromJson(m).toJson(),
    'favorite-command': (m) => v22library.FavoriteCommand.fromJson(m).toJson(),
    'favorite-state': (m) => v22library.FavoriteState.fromJson(m).toJson(),
    'library-query': (m) => v22library.LibraryQuery.fromJson(m).toJson(),
    'library-entry': (m) => v22library.LibraryEntry.fromJson(m).toJson(),
    'library-page': (m) => v22library.LibraryPage.fromJson(m).toJson(),
    'review-history-entry': (m) => v22library.ReviewHistoryEntry.fromJson(m).toJson(),
    'review-history-page': (m) => v22library.ReviewHistoryPage.fromJson(m).toJson(),
    'feedback-receipt': (m) => v22library.FeedbackReceipt.fromJson(m).toJson(),
  },
};

final requests = <String, Map<String, dynamic>>{
  '2.1.0': {
    'login': const v1server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v1server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v1feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.1.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.2.0': {
    'login': const v2server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v2server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v2feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.2.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.3.0': {
    'login': const v3server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v3server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v3feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.3.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.4.0': {
    'login': const v4server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v4server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v4feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.4.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.5.0': {
    'login': const v5server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v5server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v5feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.5.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.6.0': {
    'login': const v6server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v6server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v6feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.6.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.7.0': {
    'login': const v7server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v7server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v7feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.7.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.8.0': {
    'login': const v8server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v8server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v8feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.8.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.9.0': {
    'login': const v9server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v9server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v9feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.9.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.10.0': {
    'login': const v10server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v10server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v10feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.10.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.11.0': {
    'login': const v11server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v11server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v11feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.11.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.12.0': {
    'login': const v12server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v12server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v12feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.12.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.13.0': {
    'portable-pack': v13imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.13.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v13server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v13server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v13feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.13.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.14.0': {
    'explain': const v14card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v14card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v14imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.14.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v14server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v14server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v14feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.14.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },

  '2.15.0': {
    'password-reset': const v15password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v15card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v15card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v15imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.15.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v15server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v15server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v15feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.15.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.16.0': {
    'password-reset': const v16password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v16card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v16card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v16imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.16.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v16server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v16server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v16feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.16.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v16diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.16.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.17.0': {
    'password-reset': const v17password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v17card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v17card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v17imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v17server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v17server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v17feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v17diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v17content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v17content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v17content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.17.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.18.0': {
    'password-reset': const v18password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v18card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v18card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v18imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v18server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v18server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v18feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v18diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v18content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v18content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v18content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.18.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.19.0': {
    'password-reset': const v19password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v19card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v19card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v19imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v19server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v19server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v19feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v19diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v19content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v19content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v19content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
  },
  '2.20.0': {
    'password-reset': const v20password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v20card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v20card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v20imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v20server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v20server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v20feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v20diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v20content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v20content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v20content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.20.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
    'favorite': const v20library.FavoriteCommand(
      operationId: 'compatibility-favorite',
      desiredState: false,
      expectedRevision: 0,
    ).toJson(),
  },
  '2.21.0': {
    'password-reset': const v21password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v21card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v21card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v21imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v21server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v21server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v21feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v21diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v21content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v21content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v21content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.21.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
    'favorite': const v21library.FavoriteCommand(
      operationId: 'compatibility-favorite',
      desiredState: false,
      expectedRevision: 0,
    ).toJson(),
  },

  '2.22.0': {
    'retention': const v22controls.RetentionCommand(expectedRevision: 0, desiredRetention: 0.85).toJson(),
    'card-control': const v22controls.CardControlCommand(expectedRevision: 0, action: 'bury').toJson(),
    'password-reset': const v22password.PasswordEmailRequest(email: 'learner@example.com').toJson(),
    'explain': const v22card.ExplainRequest(requestId: 'compatibility-explanation', locale: 'en-US').toJson(),
    'explain_reconcile': const v22card.ExplainReconcileRequest(inputTokens: 10, outputTokens: 2).toJson(),
    'portable-pack': v22imports.PortableDeckPack.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/portable-deck-pack.json').readAsStringSync()),
      ),
    ).toJson(),
    'login': const v22server.LoginRequest(email: 'learner@example.com', password: 'fixture-password').toJson(),
    'register': const v22server.RegisterRequest(
      email: 'learner@example.com',
      password: 'fixture-password',
      displayName: 'Learner',
      tenantName: 'Workspace',
    ).toJson(),
    'feedback': v22feedback.FeedbackBatch.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/feedback-batch.json').readAsStringSync()),
      ),
    ).toJson(),
    'diagnostic': v22diagnostic.DiagnosticReport.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/diagnostic-report.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-save': v22content.CardSave.fromJson(
      asJsonMap(jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/card-save.json').readAsStringSync())),
    ).toJson(),
    'author-publish': v22content.PublicationCommand.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/publication-command.json').readAsStringSync()),
      ),
    ).toJson(),
    'author-report': v22content.ReportCreate.fromJson(
      asJsonMap(
        jsonDecode(File('compatibility/history/2.22.0/protocol/fixtures/report-create.json').readAsStringSync()),
      ),
    ).toJson(),
    'favorite': const v22library.FavoriteCommand(
      operationId: 'compatibility-favorite',
      desiredState: false,
      expectedRevision: 0,
    ).toJson(),
  },
};

JsonMap fixture(String name) => asJsonMap(jsonDecode(File('protocol/fixtures/$name.json').readAsStringSync()));

void main() {
  test('frozen 2.19 access optional fields preserve absent and present identity', () {
    final minimal = <String, dynamic>{'id': 'id', 'kind': 'future', 'status': 'unknown'};
    expect(v19access.AccessSummary.fromJson(minimal).toJson(), minimal);
    expect(v19access.AccessPage.fromJson({'items': []}).toJson(), {'items': []});
    final full = asJsonMap(
      jsonDecode(File('compatibility/history/2.19.0/protocol/fixtures/access-summary.json').readAsStringSync()),
    );
    expect(v19access.AccessSummary.fromJson(full).toJson(), full);
    final current = fixture('access-summary');
    expect(current['scopes_limited'], false);
    expect(v19access.AccessSummary.fromJson(current).toJson(), full);
  });
  for (final checkpoint in consumers.entries) {
    test('frozen ${checkpoint.key} consumes current responses and rejects invalid required values', () {
      for (final entry in checkpoint.value.entries) {
        final raw = fixture(entry.key)..['future_field'] = true;
        final decoded = asJsonMap(entry.value(raw));
        expect(decoded, isNotEmpty);
        if (entry.key == 'card') {
          expect(decoded['id'], raw['id']);
          final front = asJsonMap(decoded['front']);
          final back = asJsonMap(decoded['back']);
          expect(front['title'], asJsonMap(raw['front'])['title']);
          expect(front.containsKey('title_lang'), isFalse);
          expect(asJsonMap((back['blocks'] as List).first).containsKey('lang'), isFalse);
          final invalid = fixture('card')..['id'] = 42;
          expect(() => entry.value(invalid), throwsA(anything));
        }
        final historical = File('compatibility/history/${checkpoint.key}/protocol/fixtures/${entry.key}.json');
        if (historical.existsSync()) {
          expect(entry.value(asJsonMap(jsonDecode(historical.readAsStringSync()))), isNotNull);
        }
      }
      final oldPage = asJsonMap(
        jsonDecode(File('compatibility/history/${checkpoint.key}/protocol/fixtures/feed-page.json').readAsStringSync()),
      );
      final currentPage = FeedPage.fromJson(oldPage);
      expect(currentPage.sessionId, oldPage['session_id']);
      expect(currentPage.items.first.card.id, asJsonMap(asJsonMap((oldPage['items'] as List).first)['card'])['id']);
      if (int.parse(checkpoint.key.split('.')[1]) < 8) {
        expect(currentPage.items.first.deliveryId, isNull);
      }
      final request = requests[checkpoint.key]!;
      expect(request['login'], fixture('login-request'));
      // 旧编码器应保留原有字段，省略新增的托管声明。
      final legacyRegistration = fixture('register-request')..remove('consent');
      expect(request['register'], legacyRegistration);
      final info = ServerInfo.fromJson(
        asJsonMap(
          checkpoint.value['server-info']!(
            asJsonMap(
              jsonDecode(
                File('compatibility/history/${checkpoint.key}/protocol/fixtures/server-info.json').readAsStringSync(),
              ),
            ),
          ),
        ),
      );
      expect(info.opaqueSessions, int.parse(checkpoint.key.split('.')[1]) >= 7);
      expect(info.supportsLifecycle, int.parse(checkpoint.key.split('.')[1]) >= 10);
    });
  }
  final requestPath = Platform.environment['LEARNTOK_COMPAT_REQUESTS'];
  if (requestPath != null) {
    test('emit frozen request encoders for the real router tier', () {
      File(requestPath).writeAsStringSync(jsonEncode(requests));
    });
  }
  final responsesPath = Platform.environment['LEARNTOK_COMPAT_RESPONSES'];
  if (responsesPath != null) {
    test('frozen consumers parse actual current router responses', () {
      final rows = asJsonMap(jsonDecode(File(responsesPath).readAsStringSync()));
      expect(rows.keys.toSet(), consumers.keys.toSet());
      for (final row in rows.entries) {
        for (final response in asJsonMap(row.value).entries) {
          expect(consumers[row.key]![response.key]!(asJsonMap(response.value)), isNotNull);
        }
      }
    });
  }
}
