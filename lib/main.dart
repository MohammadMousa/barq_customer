import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'home.dart';

void main() => runApp(
  BarqApp(
    kind: AppKind.customer,
    home: (session) => CustomerHome(session: session),
    // Small links under the sign-in button; only what is published shows.
    signInFooter: (session) => PageLinks(
      session,
      const ['terms', 'privacy'],
      wrap: true,
      builder: (title, open) => TextButton(onPressed: open, child: Text(title)),
    ),
  ),
);
