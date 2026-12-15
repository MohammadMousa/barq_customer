import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';

import 'home.dart';

void main() => runApp(
  BarqApp(
    kind: AppKind.customer,
    home: (session) => CustomerHome(session: session),
  ),
);
