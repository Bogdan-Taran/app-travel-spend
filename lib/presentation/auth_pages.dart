import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import 'view_model.dart';
import 'widgets.dart';
import 'preferences.dart';

Future<void> enterApp(BuildContext context) async {
  await (await SharedPreferences.getInstance()).setBool('started', true);
  if (context.mounted) context.go('/trips');
}

class AuthPage extends ConsumerStatefulWidget {
  final String mode;
  const AuthPage({super.key, this.mode = 'welcome'});
  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController(),
      password = TextEditingController(),
      repeat = TextEditingController();
  bool hidden = true;
  @override
  void dispose() {
    username.dispose();
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final register = widget.mode == 'register',
        welcome = widget.mode == 'welcome',
        guest = widget.mode == 'guest';
    final content = PageBody(
      maxWidth: 440,
      shrinkWrap: welcome && MediaQuery.sizeOf(context).width < 1024,
      children: [
        if (welcome) ...[
          const Heading(
            'Расходы без границ',
            subtitle: 'Все валюты, участники и покупки\nв одном путешествии.',
          ),
          const Notice(
            'Работает без интернета',
            icon: Icons.cloud_off_outlined,
          ),
          ActionButton(
            'Войти',
            onPressed: () async {
              context.push('/login');
            },
          ),
          ActionButton(
            'Создать аккаунт',
            secondary: true,
            onPressed: () async {
              context.push('/register');
            },
          ),
          ActionButton(
            'Продолжить гостем',
            secondary: true,
            onPressed: () async {
              context.push('/guest');
            },
          ),
          const SizedBox(height: 12),
          const UiText(
            'TravelSpend · Личные путешествия',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ] else if (guest) ...[
          const Heading(
            'Попробуйте в своём темпе',
            subtitle: 'Все основные функции доступны локально.',
          ),
          const MenuTile(
            'Путешествия и расходы',
            icon: Icons.near_me_outlined,
            subtitle: 'Создавайте без интернета',
          ),
          const MenuTile(
            'Свои категории и участники',
            icon: Icons.people_outline,
            subtitle: 'Без отдельных аккаунтов',
          ),
          const Notice(
            'Данные хранятся только на этом устройстве. Для переноса войдите в аккаунт.',
            warning: true,
          ),
          ActionButton(
            'Начать путешествие',
            onPressed: () async {
              await enterApp(context);
            },
          ),
          ActionButton(
            'Войти и синхронизировать',
            secondary: true,
            onPressed: () async {
              context.push('/login');
            },
          ),
        ] else ...[
          Heading(
            register ? 'Впереди столько дорог' : 'Войти в TravelSpend',
            subtitle: register
                ? 'Сохраняйте путешествия между устройствами'
                : 'Продолжите свои путешествия',
          ),
          Form(
            key: form,
            child: Column(
              children: [
                FormFieldLabel(
                  'Логин',
                  child: TextFormField(
                    controller: username,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    validator: (v) => v == null || v.isEmpty
                        ? 'Введите логин'
                        : register &&
                              !RegExp(r'^[a-zA-Z0-9_]{3,64}$').hasMatch(v)
                        ? 'От 3 до 64 латинских букв, цифр или _'
                        : null,
                  ),
                ),
                FormFieldLabel(
                  'Пароль',
                  child: TextFormField(
                    controller: password,
                    obscureText: hidden,
                    autofillHints: [
                      register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    textInputAction: register
                        ? TextInputAction.next
                        : TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: register ? 'Не менее 10 символов' : null,
                      suffixIcon: IconButton(
                        tooltip: hidden ? 'Показать пароль' : 'Скрыть пароль',
                        onPressed: () => setState(() => hidden = !hidden),
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.isEmpty
                        ? 'Введите пароль'
                        : register && v.length < 10
                        ? 'Не менее 10 символов'
                        : null,
                  ),
                ),
                if (register)
                  FormFieldLabel(
                    'Повторите пароль',
                    child: TextFormField(
                      controller: repeat,
                      obscureText: hidden,
                      validator: (v) =>
                          v != password.text ? 'Пароли не совпадают' : null,
                    ),
                  ),
                ActionButton(
                  register ? 'Создать аккаунт' : 'Войти',
                  onPressed: () async {
                    if (!form.currentState!.validate()) return;
                    await ref
                        .read(ledgerProvider.notifier)
                        .login(
                          username.text.trim(),
                          password.text,
                          register: register,
                        );
                    if (context.mounted) await enterApp(context);
                  },
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: UiText(
              'или',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ),
          ActionButton(
            'Войти через Google',
            secondary: true,
            onPressed: () async {
              await ref.read(ledgerProvider.notifier).google();
              if (context.mounted) await enterApp(context);
            },
          ),
          if (!register)
            ActionButton(
              'Нет аккаунта? Зарегистрироваться',
              secondary: true,
              onPressed: () async {
                context.push('/register');
              },
            ),
          ActionButton(
            'Продолжить гостем',
            secondary: true,
            onPressed: () async {
              await enterApp(context);
            },
          ),
          if (register)
            const UiText(
              'Пароль хранится в защищённом виде.\nИмена участников не требуют аккаунтов.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
        ],
      ],
    );
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final heroContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 240),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(desktop ? 48 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Brand(),
              SizedBox(height: desktop ? 100 : 26),
              Text(
                desktop
                    ? 'Путешествуйте.\nСчитайте легко.'
                    : 'Каждое путешествие.\nПод вашим контролем.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: desktop ? 40 : 28,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              if (desktop) ...[
                const SizedBox(height: 24),
                const UiText(
                  'Все расходы, валюты и участники\nв одном путешествии. Даже без сети.',
                  style: TextStyle(color: Colors.white, height: 1.6),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final hero = Tropical(
      child: desktop ? SingleChildScrollView(child: heroContent) : heroContent,
    );
    return Scaffold(
      appBar: !desktop && !welcome
          ? AppBar(
              title: Text(
                guest
                    ? 'Без регистрации'
                    : register
                    ? 'Новый аккаунт'
                    : 'С возвращением',
              ),
              leading: IconButton(
                tooltip: 'Назад',
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/welcome'),
                icon: const Icon(Icons.arrow_back),
              ),
            )
          : null,
      body: desktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 45, child: hero),
                Expanded(
                  flex: 55,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 64),
                    child: content,
                  ),
                ),
              ],
            )
          : welcome
          ? LayoutBuilder(
              builder: (ctx, box) => SingleChildScrollView(
                child: Column(children: [hero, content]),
              ),
            )
          : SafeArea(child: content),
    );
  }
}
