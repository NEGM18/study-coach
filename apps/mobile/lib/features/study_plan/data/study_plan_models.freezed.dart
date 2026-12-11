// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'study_plan_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$StudyPlanActivityDto {

 int get topicId; int get position; String get action; int get minutes; DateTime get updatedAt; double? get mastery;
/// Create a copy of StudyPlanActivityDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StudyPlanActivityDtoCopyWith<StudyPlanActivityDto> get copyWith => _$StudyPlanActivityDtoCopyWithImpl<StudyPlanActivityDto>(this as StudyPlanActivityDto, _$identity);

  /// Serializes this StudyPlanActivityDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as StudyPlanActivityDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StudyPlanActivityDto&&(identical(other.topicId, _this.topicId) || other.topicId == _this.topicId)&&(identical(other.position, _this.position) || other.position == _this.position)&&(identical(other.action, _this.action) || other.action == _this.action)&&(identical(other.minutes, _this.minutes) || other.minutes == _this.minutes)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.mastery, _this.mastery) || other.mastery == _this.mastery));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as StudyPlanActivityDto;
  return Object.hash(runtimeType,_this.topicId,_this.position,_this.action,_this.minutes,_this.updatedAt,_this.mastery);
}

@override
String toString() {
  final _this = this as StudyPlanActivityDto;
  return 'StudyPlanActivityDto(topicId: ${_this.topicId}, position: ${_this.position}, action: ${_this.action}, minutes: ${_this.minutes}, updatedAt: ${_this.updatedAt}, mastery: ${_this.mastery})';
}


}

/// @nodoc
abstract mixin class $StudyPlanActivityDtoCopyWith<$Res>  {
  factory $StudyPlanActivityDtoCopyWith(StudyPlanActivityDto value, $Res Function(StudyPlanActivityDto) _then) = _$StudyPlanActivityDtoCopyWithImpl;
@useResult
$Res call({
 int topicId, int position, String action, int minutes, DateTime updatedAt, double? mastery
});




}
/// @nodoc
class _$StudyPlanActivityDtoCopyWithImpl<$Res>
    implements $StudyPlanActivityDtoCopyWith<$Res> {
  _$StudyPlanActivityDtoCopyWithImpl(this._self, this._then);

  final StudyPlanActivityDto _self;
  final $Res Function(StudyPlanActivityDto) _then;

/// Create a copy of StudyPlanActivityDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? topicId = null,Object? position = null,Object? action = null,Object? minutes = null,Object? updatedAt = null,Object? mastery = freezed,}) {
  return _then(StudyPlanActivityDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as int,action: null == action ? _self.action : action // ignore: cast_nullable_to_non_nullable
as String,minutes: null == minutes ? _self.minutes : minutes // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,mastery: freezed == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}

}


/// Adds pattern-matching-related methods to [StudyPlanActivityDto].
extension StudyPlanActivityDtoPatterns on StudyPlanActivityDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _StudyPlanActivityDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _StudyPlanActivityDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _StudyPlanActivityDto value)  $default,){
final _that = this;
switch (_that) {
case _StudyPlanActivityDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _StudyPlanActivityDto value)?  $default,){
final _that = this;
switch (_that) {
case _StudyPlanActivityDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int topicId,  int position,  String action,  int minutes,  DateTime updatedAt,  double? mastery)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _StudyPlanActivityDto() when $default != null:
return $default(_that.topicId,_that.position,_that.action,_that.minutes,_that.updatedAt,_that.mastery);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int topicId,  int position,  String action,  int minutes,  DateTime updatedAt,  double? mastery)  $default,) {final _that = this;
switch (_that) {
case _StudyPlanActivityDto():
return $default(_that.topicId,_that.position,_that.action,_that.minutes,_that.updatedAt,_that.mastery);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int topicId,  int position,  String action,  int minutes,  DateTime updatedAt,  double? mastery)?  $default,) {final _that = this;
switch (_that) {
case _StudyPlanActivityDto() when $default != null:
return $default(_that.topicId,_that.position,_that.action,_that.minutes,_that.updatedAt,_that.mastery);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _StudyPlanActivityDto extends StudyPlanActivityDto {
  const _StudyPlanActivityDto({required this.topicId, required this.position, required this.action, required this.minutes, required this.updatedAt, this.mastery}): super._();
  factory _StudyPlanActivityDto.fromJson(Map<String, dynamic> json) => _$StudyPlanActivityDtoFromJson(json);

@override final  int topicId;
@override final  int position;
@override final  String action;
@override final  int minutes;
@override final  DateTime updatedAt;
@override final  double? mastery;

/// Create a copy of StudyPlanActivityDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$StudyPlanActivityDtoCopyWith<_StudyPlanActivityDto> get copyWith => __$StudyPlanActivityDtoCopyWithImpl<_StudyPlanActivityDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$StudyPlanActivityDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _StudyPlanActivityDto&&(identical(other.topicId, topicId) || other.topicId == topicId)&&(identical(other.position, position) || other.position == position)&&(identical(other.action, action) || other.action == action)&&(identical(other.minutes, minutes) || other.minutes == minutes)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.mastery, mastery) || other.mastery == mastery));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,topicId,position,action,minutes,updatedAt,mastery);
}

@override
String toString() {
    return 'StudyPlanActivityDto(topicId: $topicId, position: $position, action: $action, minutes: $minutes, updatedAt: $updatedAt, mastery: $mastery)';
}


}

/// @nodoc
abstract mixin class _$StudyPlanActivityDtoCopyWith<$Res> implements $StudyPlanActivityDtoCopyWith<$Res> {
  factory _$StudyPlanActivityDtoCopyWith(_StudyPlanActivityDto value, $Res Function(_StudyPlanActivityDto) _then) = __$StudyPlanActivityDtoCopyWithImpl;
@override @useResult
$Res call({
 int topicId, int position, String action, int minutes, DateTime updatedAt, double? mastery
});




}
/// @nodoc
class __$StudyPlanActivityDtoCopyWithImpl<$Res>
    implements _$StudyPlanActivityDtoCopyWith<$Res> {
  __$StudyPlanActivityDtoCopyWithImpl(this._self, this._then);

  final _StudyPlanActivityDto _self;
  final $Res Function(_StudyPlanActivityDto) _then;

/// Create a copy of StudyPlanActivityDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? topicId = null,Object? position = null,Object? action = null,Object? minutes = null,Object? updatedAt = null,Object? mastery = freezed,}) {
  return _then(_StudyPlanActivityDto(
topicId: null == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as int,action: null == action ? _self.action : action // ignore: cast_nullable_to_non_nullable
as String,minutes: null == minutes ? _self.minutes : minutes // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,mastery: freezed == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}


}

// dart format on
