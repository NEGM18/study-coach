// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'readiness_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ExamReadinessDto {

 double get coverage; int get assessedTopicCount; int get topicCount; double? get score;
/// Create a copy of ExamReadinessDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ExamReadinessDtoCopyWith<ExamReadinessDto> get copyWith => _$ExamReadinessDtoCopyWithImpl<ExamReadinessDto>(this as ExamReadinessDto, _$identity);

  /// Serializes this ExamReadinessDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ExamReadinessDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ExamReadinessDto&&(identical(other.coverage, _this.coverage) || other.coverage == _this.coverage)&&(identical(other.assessedTopicCount, _this.assessedTopicCount) || other.assessedTopicCount == _this.assessedTopicCount)&&(identical(other.topicCount, _this.topicCount) || other.topicCount == _this.topicCount)&&(identical(other.score, _this.score) || other.score == _this.score));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ExamReadinessDto;
  return Object.hash(runtimeType,_this.coverage,_this.assessedTopicCount,_this.topicCount,_this.score);
}

@override
String toString() {
  final _this = this as ExamReadinessDto;
  return 'ExamReadinessDto(coverage: ${_this.coverage}, assessedTopicCount: ${_this.assessedTopicCount}, topicCount: ${_this.topicCount}, score: ${_this.score})';
}


}

/// @nodoc
abstract mixin class $ExamReadinessDtoCopyWith<$Res>  {
  factory $ExamReadinessDtoCopyWith(ExamReadinessDto value, $Res Function(ExamReadinessDto) _then) = _$ExamReadinessDtoCopyWithImpl;
@useResult
$Res call({
 double coverage, int assessedTopicCount, int topicCount, double? score
});




}
/// @nodoc
class _$ExamReadinessDtoCopyWithImpl<$Res>
    implements $ExamReadinessDtoCopyWith<$Res> {
  _$ExamReadinessDtoCopyWithImpl(this._self, this._then);

  final ExamReadinessDto _self;
  final $Res Function(ExamReadinessDto) _then;

/// Create a copy of ExamReadinessDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? coverage = null,Object? assessedTopicCount = null,Object? topicCount = null,Object? score = freezed,}) {
  return _then(ExamReadinessDto(
coverage: null == coverage ? _self.coverage : coverage // ignore: cast_nullable_to_non_nullable
as double,assessedTopicCount: null == assessedTopicCount ? _self.assessedTopicCount : assessedTopicCount // ignore: cast_nullable_to_non_nullable
as int,topicCount: null == topicCount ? _self.topicCount : topicCount // ignore: cast_nullable_to_non_nullable
as int,score: freezed == score ? _self.score : score // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}

}


/// Adds pattern-matching-related methods to [ExamReadinessDto].
extension ExamReadinessDtoPatterns on ExamReadinessDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ExamReadinessDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ExamReadinessDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ExamReadinessDto value)  $default,){
final _that = this;
switch (_that) {
case _ExamReadinessDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ExamReadinessDto value)?  $default,){
final _that = this;
switch (_that) {
case _ExamReadinessDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double coverage,  int assessedTopicCount,  int topicCount,  double? score)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ExamReadinessDto() when $default != null:
return $default(_that.coverage,_that.assessedTopicCount,_that.topicCount,_that.score);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double coverage,  int assessedTopicCount,  int topicCount,  double? score)  $default,) {final _that = this;
switch (_that) {
case _ExamReadinessDto():
return $default(_that.coverage,_that.assessedTopicCount,_that.topicCount,_that.score);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double coverage,  int assessedTopicCount,  int topicCount,  double? score)?  $default,) {final _that = this;
switch (_that) {
case _ExamReadinessDto() when $default != null:
return $default(_that.coverage,_that.assessedTopicCount,_that.topicCount,_that.score);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _ExamReadinessDto extends ExamReadinessDto {
  const _ExamReadinessDto({required this.coverage, required this.assessedTopicCount, required this.topicCount, this.score}): super._();
  factory _ExamReadinessDto.fromJson(Map<String, dynamic> json) => _$ExamReadinessDtoFromJson(json);

@override final  double coverage;
@override final  int assessedTopicCount;
@override final  int topicCount;
@override final  double? score;

/// Create a copy of ExamReadinessDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ExamReadinessDtoCopyWith<_ExamReadinessDto> get copyWith => __$ExamReadinessDtoCopyWithImpl<_ExamReadinessDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ExamReadinessDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ExamReadinessDto&&(identical(other.coverage, coverage) || other.coverage == coverage)&&(identical(other.assessedTopicCount, assessedTopicCount) || other.assessedTopicCount == assessedTopicCount)&&(identical(other.topicCount, topicCount) || other.topicCount == topicCount)&&(identical(other.score, score) || other.score == score));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,coverage,assessedTopicCount,topicCount,score);
}

@override
String toString() {
    return 'ExamReadinessDto(coverage: $coverage, assessedTopicCount: $assessedTopicCount, topicCount: $topicCount, score: $score)';
}


}

/// @nodoc
abstract mixin class _$ExamReadinessDtoCopyWith<$Res> implements $ExamReadinessDtoCopyWith<$Res> {
  factory _$ExamReadinessDtoCopyWith(_ExamReadinessDto value, $Res Function(_ExamReadinessDto) _then) = __$ExamReadinessDtoCopyWithImpl;
@override @useResult
$Res call({
 double coverage, int assessedTopicCount, int topicCount, double? score
});




}
/// @nodoc
class __$ExamReadinessDtoCopyWithImpl<$Res>
    implements _$ExamReadinessDtoCopyWith<$Res> {
  __$ExamReadinessDtoCopyWithImpl(this._self, this._then);

  final _ExamReadinessDto _self;
  final $Res Function(_ExamReadinessDto) _then;

/// Create a copy of ExamReadinessDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? coverage = null,Object? assessedTopicCount = null,Object? topicCount = null,Object? score = freezed,}) {
  return _then(_ExamReadinessDto(
coverage: null == coverage ? _self.coverage : coverage // ignore: cast_nullable_to_non_nullable
as double,assessedTopicCount: null == assessedTopicCount ? _self.assessedTopicCount : assessedTopicCount // ignore: cast_nullable_to_non_nullable
as int,topicCount: null == topicCount ? _self.topicCount : topicCount // ignore: cast_nullable_to_non_nullable
as int,score: freezed == score ? _self.score : score // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}


}

// dart format on
