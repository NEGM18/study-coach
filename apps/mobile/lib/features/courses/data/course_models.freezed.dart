// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'course_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$CourseDto {

 int get courseId; String get code; String get name; String get nameAr; String get description;
/// Create a copy of CourseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CourseDtoCopyWith<CourseDto> get copyWith => _$CourseDtoCopyWithImpl<CourseDto>(this as CourseDto, _$identity);

  /// Serializes this CourseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CourseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CourseDto&&(identical(other.courseId, _this.courseId) || other.courseId == _this.courseId)&&(identical(other.code, _this.code) || other.code == _this.code)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.nameAr, _this.nameAr) || other.nameAr == _this.nameAr)&&(identical(other.description, _this.description) || other.description == _this.description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CourseDto;
  return Object.hash(runtimeType,_this.courseId,_this.code,_this.name,_this.nameAr,_this.description);
}

@override
String toString() {
  final _this = this as CourseDto;
  return 'CourseDto(courseId: ${_this.courseId}, code: ${_this.code}, name: ${_this.name}, nameAr: ${_this.nameAr}, description: ${_this.description})';
}


}

/// @nodoc
abstract mixin class $CourseDtoCopyWith<$Res>  {
  factory $CourseDtoCopyWith(CourseDto value, $Res Function(CourseDto) _then) = _$CourseDtoCopyWithImpl;
@useResult
$Res call({
 int courseId, String code, String name, String nameAr, String description
});




}
/// @nodoc
class _$CourseDtoCopyWithImpl<$Res>
    implements $CourseDtoCopyWith<$Res> {
  _$CourseDtoCopyWithImpl(this._self, this._then);

  final CourseDto _self;
  final $Res Function(CourseDto) _then;

/// Create a copy of CourseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? courseId = null,Object? code = null,Object? name = null,Object? nameAr = null,Object? description = null,}) {
  return _then(CourseDto(
courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameAr: null == nameAr ? _self.nameAr : nameAr // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CourseDto].
extension CourseDtoPatterns on CourseDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CourseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CourseDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CourseDto value)  $default,){
final _that = this;
switch (_that) {
case _CourseDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CourseDto value)?  $default,){
final _that = this;
switch (_that) {
case _CourseDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int courseId,  String code,  String name,  String nameAr,  String description)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CourseDto() when $default != null:
return $default(_that.courseId,_that.code,_that.name,_that.nameAr,_that.description);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int courseId,  String code,  String name,  String nameAr,  String description)  $default,) {final _that = this;
switch (_that) {
case _CourseDto():
return $default(_that.courseId,_that.code,_that.name,_that.nameAr,_that.description);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int courseId,  String code,  String name,  String nameAr,  String description)?  $default,) {final _that = this;
switch (_that) {
case _CourseDto() when $default != null:
return $default(_that.courseId,_that.code,_that.name,_that.nameAr,_that.description);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _CourseDto extends CourseDto {
  const _CourseDto({required this.courseId, required this.code, required this.name, this.nameAr = '', this.description = ''}): super._();
  factory _CourseDto.fromJson(Map<String, dynamic> json) => _$CourseDtoFromJson(json);

@override final  int courseId;
@override final  String code;
@override final  String name;
@override@JsonKey() final  String nameAr;
@override@JsonKey() final  String description;

/// Create a copy of CourseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CourseDtoCopyWith<_CourseDto> get copyWith => __$CourseDtoCopyWithImpl<_CourseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CourseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CourseDto&&(identical(other.courseId, courseId) || other.courseId == courseId)&&(identical(other.code, code) || other.code == code)&&(identical(other.name, name) || other.name == name)&&(identical(other.nameAr, nameAr) || other.nameAr == nameAr)&&(identical(other.description, description) || other.description == description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,courseId,code,name,nameAr,description);
}

@override
String toString() {
    return 'CourseDto(courseId: $courseId, code: $code, name: $name, nameAr: $nameAr, description: $description)';
}


}

/// @nodoc
abstract mixin class _$CourseDtoCopyWith<$Res> implements $CourseDtoCopyWith<$Res> {
  factory _$CourseDtoCopyWith(_CourseDto value, $Res Function(_CourseDto) _then) = __$CourseDtoCopyWithImpl;
@override @useResult
$Res call({
 int courseId, String code, String name, String nameAr, String description
});




}
/// @nodoc
class __$CourseDtoCopyWithImpl<$Res>
    implements _$CourseDtoCopyWith<$Res> {
  __$CourseDtoCopyWithImpl(this._self, this._then);

  final _CourseDto _self;
  final $Res Function(_CourseDto) _then;

/// Create a copy of CourseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? courseId = null,Object? code = null,Object? name = null,Object? nameAr = null,Object? description = null,}) {
  return _then(_CourseDto(
courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameAr: null == nameAr ? _self.nameAr : nameAr // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$TopicDto {

 int get topicId; int get courseId; String get name; String get description;
/// Create a copy of TopicDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TopicDtoCopyWith<TopicDto> get copyWith => _$TopicDtoCopyWithImpl<TopicDto>(this as TopicDto, _$identity);

  /// Serializes this TopicDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TopicDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TopicDto&&(identical(other.topicId, _this.topicId) || other.topicId == _this.topicId)&&(identical(other.courseId, _this.courseId) || other.courseId == _this.courseId)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TopicDto;
  return Object.hash(runtimeType,_this.topicId,_this.courseId,_this.name,_this.description);
}

@override
String toString() {
  final _this = this as TopicDto;
  return 'TopicDto(topicId: ${_this.topicId}, courseId: ${_this.courseId}, name: ${_this.name}, description: ${_this.description})';
}


}

/// @nodoc
abstract mixin class $TopicDtoCopyWith<$Res>  {
  factory $TopicDtoCopyWith(TopicDto value, $Res Function(TopicDto) _then) = _$TopicDtoCopyWithImpl;
@useResult
$Res call({
 int topicId, int courseId, String name, String description
});




}
/// @nodoc
class _$TopicDtoCopyWithImpl<$Res>
    implements $TopicDtoCopyWith<$Res> {
  _$TopicDtoCopyWithImpl(this._self, this._then);

  final TopicDto _self;
  final $Res Function(TopicDto) _then;

/// Create a copy of TopicDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? topicId = null,Object? courseId = null,Object? name = null,Object? description = null,}) {
  return _then(TopicDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [TopicDto].
extension TopicDtoPatterns on TopicDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TopicDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TopicDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TopicDto value)  $default,){
final _that = this;
switch (_that) {
case _TopicDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TopicDto value)?  $default,){
final _that = this;
switch (_that) {
case _TopicDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int topicId,  int courseId,  String name,  String description)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TopicDto() when $default != null:
return $default(_that.topicId,_that.courseId,_that.name,_that.description);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int topicId,  int courseId,  String name,  String description)  $default,) {final _that = this;
switch (_that) {
case _TopicDto():
return $default(_that.topicId,_that.courseId,_that.name,_that.description);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int topicId,  int courseId,  String name,  String description)?  $default,) {final _that = this;
switch (_that) {
case _TopicDto() when $default != null:
return $default(_that.topicId,_that.courseId,_that.name,_that.description);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _TopicDto extends TopicDto {
  const _TopicDto({required this.topicId, required this.courseId, required this.name, this.description = ''}): super._();
  factory _TopicDto.fromJson(Map<String, dynamic> json) => _$TopicDtoFromJson(json);

@override final  int topicId;
@override final  int courseId;
@override final  String name;
@override@JsonKey() final  String description;

/// Create a copy of TopicDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TopicDtoCopyWith<_TopicDto> get copyWith => __$TopicDtoCopyWithImpl<_TopicDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TopicDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TopicDto&&(identical(other.topicId, topicId) || other.topicId == topicId)&&(identical(other.courseId, courseId) || other.courseId == courseId)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,topicId,courseId,name,description);
}

@override
String toString() {
    return 'TopicDto(topicId: $topicId, courseId: $courseId, name: $name, description: $description)';
}


}

/// @nodoc
abstract mixin class _$TopicDtoCopyWith<$Res> implements $TopicDtoCopyWith<$Res> {
  factory _$TopicDtoCopyWith(_TopicDto value, $Res Function(_TopicDto) _then) = __$TopicDtoCopyWithImpl;
@override @useResult
$Res call({
 int topicId, int courseId, String name, String description
});




}
/// @nodoc
class __$TopicDtoCopyWithImpl<$Res>
    implements _$TopicDtoCopyWith<$Res> {
  __$TopicDtoCopyWithImpl(this._self, this._then);

  final _TopicDto _self;
  final $Res Function(_TopicDto) _then;

/// Create a copy of TopicDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? topicId = null,Object? courseId = null,Object? name = null,Object? description = null,}) {
  return _then(_TopicDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$CourseMembershipDto {

 int get courseId; String get role;
/// Create a copy of CourseMembershipDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CourseMembershipDtoCopyWith<CourseMembershipDto> get copyWith => _$CourseMembershipDtoCopyWithImpl<CourseMembershipDto>(this as CourseMembershipDto, _$identity);

  /// Serializes this CourseMembershipDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CourseMembershipDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CourseMembershipDto&&(identical(other.courseId, _this.courseId) || other.courseId == _this.courseId)&&(identical(other.role, _this.role) || other.role == _this.role));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CourseMembershipDto;
  return Object.hash(runtimeType,_this.courseId,_this.role);
}

@override
String toString() {
  final _this = this as CourseMembershipDto;
  return 'CourseMembershipDto(courseId: ${_this.courseId}, role: ${_this.role})';
}


}

/// @nodoc
abstract mixin class $CourseMembershipDtoCopyWith<$Res>  {
  factory $CourseMembershipDtoCopyWith(CourseMembershipDto value, $Res Function(CourseMembershipDto) _then) = _$CourseMembershipDtoCopyWithImpl;
@useResult
$Res call({
 int courseId, String role
});




}
/// @nodoc
class _$CourseMembershipDtoCopyWithImpl<$Res>
    implements $CourseMembershipDtoCopyWith<$Res> {
  _$CourseMembershipDtoCopyWithImpl(this._self, this._then);

  final CourseMembershipDto _self;
  final $Res Function(CourseMembershipDto) _then;

/// Create a copy of CourseMembershipDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? courseId = null,Object? role = null,}) {
  return _then(CourseMembershipDto(
courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CourseMembershipDto].
extension CourseMembershipDtoPatterns on CourseMembershipDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CourseMembershipDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CourseMembershipDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CourseMembershipDto value)  $default,){
final _that = this;
switch (_that) {
case _CourseMembershipDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CourseMembershipDto value)?  $default,){
final _that = this;
switch (_that) {
case _CourseMembershipDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int courseId,  String role)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CourseMembershipDto() when $default != null:
return $default(_that.courseId,_that.role);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int courseId,  String role)  $default,) {final _that = this;
switch (_that) {
case _CourseMembershipDto():
return $default(_that.courseId,_that.role);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int courseId,  String role)?  $default,) {final _that = this;
switch (_that) {
case _CourseMembershipDto() when $default != null:
return $default(_that.courseId,_that.role);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _CourseMembershipDto implements CourseMembershipDto {
  const _CourseMembershipDto({required this.courseId, required this.role});
  factory _CourseMembershipDto.fromJson(Map<String, dynamic> json) => _$CourseMembershipDtoFromJson(json);

@override final  int courseId;
@override final  String role;

/// Create a copy of CourseMembershipDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CourseMembershipDtoCopyWith<_CourseMembershipDto> get copyWith => __$CourseMembershipDtoCopyWithImpl<_CourseMembershipDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CourseMembershipDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CourseMembershipDto&&(identical(other.courseId, courseId) || other.courseId == courseId)&&(identical(other.role, role) || other.role == role));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,courseId,role);
}

@override
String toString() {
    return 'CourseMembershipDto(courseId: $courseId, role: $role)';
}


}

/// @nodoc
abstract mixin class _$CourseMembershipDtoCopyWith<$Res> implements $CourseMembershipDtoCopyWith<$Res> {
  factory _$CourseMembershipDtoCopyWith(_CourseMembershipDto value, $Res Function(_CourseMembershipDto) _then) = __$CourseMembershipDtoCopyWithImpl;
@override @useResult
$Res call({
 int courseId, String role
});




}
/// @nodoc
class __$CourseMembershipDtoCopyWithImpl<$Res>
    implements _$CourseMembershipDtoCopyWith<$Res> {
  __$CourseMembershipDtoCopyWithImpl(this._self, this._then);

  final _CourseMembershipDto _self;
  final $Res Function(_CourseMembershipDto) _then;

/// Create a copy of CourseMembershipDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? courseId = null,Object? role = null,}) {
  return _then(_CourseMembershipDto(
courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
